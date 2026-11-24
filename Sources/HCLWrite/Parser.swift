// This "parser" does no parsing of its own. The native syntax parser in
// HCLSyntax parses the source, and then the source ranges of its tree split
// the raw tokens into the nodes of this tree.
//
// Most of the work of the native parser is thrown away here. But parsing to
// evaluate is the main use of HCL, and changing and printing source again
// is an edge case of a few tools. So the main parser stays free of the
// extra work with tokens.
//
// If the parse has errors, there is no file, because the tokens of a
// partial tree are not reliable.
//
// The parse of nested bodies and expressions is recursive. The functions here
// return a Trampoline and run on a stack on the heap.

import Cty
import HCL

extension HCLWrite {
  static func parse(
    _ source: [UInt8], filename: String, start: HCLPosition
  ) -> HCLResult<File?> {
    let (file, diagnostics) = HCLSyntax.parseConfiguration(source, filename: filename, start: start)
      .pair
    if diagnostics.hasErrors {
      return HCLResult(nil, diagnostics: diagnostics)
    }

    // The native tokens have the source ranges that match the ranges in the
    // tree. The writer tokens have only relative positions, which suit
    // changes and writing. Both sequences have the same indices.
    let (nativeTokens, lexDiagnostics) = HCLSyntax.lexConfiguration(
      source, filename: filename, start: start
    ).pair
    if lexDiagnostics.hasErrors {
      return HCLResult(nil, diagnostics: lexDiagnostics)
    }
    let from = InputTokens(nativeTokens: nativeTokens, writerTokens: writerTokens(nativeTokens))

    let body = parseBody(file.body as! HCLSyntax.Body, from).run()
    let result = File(sourceBytes: source)
    result.bodyNode = body.within
    result.children.append(TokenList(body.before.tokens))
    result.children.appendNode(body.within)
    result.children.append(TokenList(body.after.tokens))
    return HCLResult(result, diagnostics: lexDiagnostics)
  }

  /// Parses an expression, as ``parse(_:filename:start:)`` parses a file.
  static func parseExpr(
    _ source: [UInt8], filename: String, start: HCLPosition
  ) -> HCLResult<Expression?> {
    let (expression, diagnostics) = HCLSyntax.parseExpression(
      source, filename: filename, start: start
    ).pair
    if diagnostics.hasErrors {
      return HCLResult(nil, diagnostics: diagnostics)
    }

    var (nativeTokens, lexDiagnostics) = HCLSyntax.lexConfiguration(
      source, filename: filename, start: start
    ).pair
    if lexDiagnostics.hasErrors {
      return HCLResult(nil, diagnostics: lexDiagnostics)
    }

    // The EOF token is synthetic, so it is not part of the expression.
    if nativeTokens.last?.type == .endOfFile {
      nativeTokens.removeLast()
    }
    let from = InputTokens(nativeTokens: nativeTokens, writerTokens: writerTokens(nativeTokens))
    let node = parseExpression(expression, from.partition(expression.range).within).run()
    return HCLResult(node.content(as: Expression.self), diagnostics: lexDiagnostics)
  }

  /// Native tokens and the writer tokens made from them, with the same
  /// indices.
  struct InputTokens {
    var nativeTokens: ArraySlice<HCLSyntax.Token>
    var writerTokens: ArraySlice<Token>

    init(nativeTokens: [HCLSyntax.Token], writerTokens: TokenSequence) {
      self.nativeTokens = nativeTokens[...]
      self.writerTokens = writerTokens[...]
    }

    init() {
      nativeTokens = []
      writerTokens = []
    }

    private init(_ nativeTokens: ArraySlice<HCLSyntax.Token>, _ writerTokens: ArraySlice<Token>) {
      self.nativeTokens = nativeTokens
      self.writerTokens = writerTokens
    }

    var count: Int { nativeTokens.count }

    var tokens: TokenSequence { TokenSequence(writerTokens) }

    /// The tokens from offset `start` to offset `end`, relative to this
    /// slice.
    func slice(_ start: Int, _ end: Int) -> InputTokens {
      let base = nativeTokens.startIndex
      let writerBase = writerTokens.startIndex
      return InputTokens(
        nativeTokens[(base + start)..<(base + end)],
        writerTokens[(writerBase + start)..<(writerBase + end)])
    }

    /// Splits the tokens around the tokens of the range.
    func partition(_ range: HCLRange) -> Partition<InputTokens> {
      let (start, end) = partitionTokens(nativeTokens, range)
      return partition(from: start, to: end)
    }

    private func partition(from start: Int, to end: Int) -> Partition<InputTokens> {
      Partition(before: slice(0, start), within: slice(start, end), after: slice(end, count))
    }

    /// Splits the tokens around the first token of the type, or gives nil
    /// if there is none.
    func partitionIfPresent(_ type: HCLSyntax.TokenType) -> Partition<Token>? {
      guard let index = writerTokens.firstIndex(where: { $0.type == type }) else { return nil }
      let offset = index - writerTokens.startIndex
      return Partition(
        before: slice(0, offset), within: writerTokens[index], after: slice(offset + 1, count))
    }

    /// Splits the tokens around the first token of the type.
    ///
    /// - Precondition: There is such a token.
    func partition(_ type: HCLSyntax.TokenType) -> Partition<Token> {
      guard let result = partitionIfPresent(type) else {
        preconditionFailure("there is no token of type \(type)")
      }
      return result
    }

    /// Like ``partition(_:)``, but the middle part also has the lead and
    /// line comments of the range.
    func partitionIncludingComments(_ range: HCLRange) -> Partition<InputTokens> {
      var (start, end) = partitionTokens(nativeTokens, range)
      let base = nativeTokens.startIndex
      start = partitionLeadCommentTokens(nativeTokens[base..<(base + start)])
      let (_, afterNewline) = HCLWrite.partitionLineEndTokens(nativeTokens[(base + end)...])
      end += afterNewline
      return partition(from: start, to: end)
    }

    /// Splits the tokens around an item of a body, and finds the comments
    /// of the item.
    func partitionBodyItem(_ range: HCLRange) -> Partition<ItemTokens> {
      let parts = partition(range)
      let leadComments = partitionLeadCommentTokens(parts.before.nativeTokens)
      let (afterComments, afterNewline) = HCLWrite.partitionLineEndTokens(parts.after.nativeTokens)
      return Partition(
        before: parts.before.slice(0, leadComments),
        within: ItemTokens(
          leadComments: parts.before.slice(leadComments, parts.before.count),
          item: parts.within,
          lineComments: parts.after.slice(0, afterComments),
          newline: parts.after.slice(afterComments, afterNewline)),
        after: parts.after.slice(afterNewline, parts.after.count))
    }
  }

  /// The tokens of an attribute or a block, with its comments.
  struct ItemTokens {
    var leadComments: InputTokens
    var item: InputTokens
    var lineComments: InputTokens
    var newline: InputTokens
  }

  /// A part of a sequence of tokens, with the tokens before it and after it.
  struct Partition<Part> {
    var before: InputTokens
    var within: Part
    var after: InputTokens
  }

  /// Finds the body in the tokens, and gives its node and the tokens before
  /// and after it.
  static func parseBody(
    _ nativeBody: HCLSyntax.Body, _ from: InputTokens
  ) -> Trampoline<Partition<NodeCell>> {
    .later {
      let parts = from.partitionIncludingComments(nativeBody.range)

      // The native tree does not keep the source order of the items, so
      // their ranges give it.
      var nativeItems: [any HCLSyntax.Node] = []
      nativeItems.reserveCapacity(nativeBody.attributes.count + nativeBody.blocks.count)
      nativeItems.append(contentsOf: nativeBody.attributes.values.map { $0 as any HCLSyntax.Node })
      nativeItems.append(contentsOf: nativeBody.blocks.map { $0 as any HCLSyntax.Node })
      sortNativeNodes(&nativeItems)

      let body = Body()
      var remaining = parts.within
      return Trampoline.forEach(nativeItems) { nativeItem in
        return parseBodyItem(nativeItem, remaining).map { item in
          if item.before.count > 0 {
            body.appendUnstructuredTokens(item.before.tokens)
          }
          body.appendItemNode(item.within)
          remaining = item.after
        }
      }.map {
        if remaining.count > 0 {
          body.appendUnstructuredTokens(remaining.tokens)
        }
        return Partition(before: parts.before, within: NodeCell(body), after: parts.after)
      }
    }
  }

  static func parseBodyItem(
    _ nativeItem: any HCLSyntax.Node, _ from: InputTokens
  ) -> Trampoline<Partition<NodeCell>> {
    .later {
      let parts = from.partitionBodyItem(nativeItem.range)
      let node =
        switch nativeItem {
        case let attribute as HCLSyntax.Attribute: parseAttribute(attribute, parts.within)
        case let block as HCLSyntax.Block: parseBlock(block, parts.within)
        default: preconditionFailure("the body has an item of an unknown kind")
        }
      return node.map { Partition(before: parts.before, within: $0, after: parts.after) }
    }
  }

  static func parseAttribute(
    _ nativeAttribute: HCLSyntax.Attribute, _ tokens: ItemTokens
  ) -> Trampoline<NodeCell> {
    .later {
      let attribute = Attribute()
      let children = attribute.children

      let leadNode = NodeCell(Comments(tokens.leadComments.tokens))
      attribute.leadCommentsNode = leadNode
      children.appendNode(leadNode)

      let name = tokens.item.partition(nativeAttribute.nameRange)
      children.appendUnstructuredTokens(name.before.tokens)
      precondition(name.within.count == 1, "attribute name is not exactly one token")
      let nameNode = NodeCell(Identifier(name.within.tokens[0]))
      attribute.nameNode = nameNode
      children.appendNode(nameNode)

      let equals = name.after.partition(nativeAttribute.equalsRange)
      children.appendUnstructuredTokens(equals.before.tokens)
      children.appendUnstructuredTokens(equals.within.tokens)

      let expression = equals.after.partition(nativeAttribute.expression.range)
      children.appendUnstructuredTokens(expression.before.tokens)
      return parseExpression(nativeAttribute.expression, expression.within).map { expressionNode in
        attribute.expressionNode = expressionNode
        children.appendNode(expressionNode)

        let lineNode = NodeCell(Comments(tokens.lineComments.tokens))
        attribute.lineCommentsNode = lineNode
        children.appendNode(lineNode)

        children.appendUnstructuredTokens(tokens.newline.tokens)

        children.appendUnstructuredTokens(expression.after.tokens)
        return NodeCell(attribute)
      }
    }
  }

  static func parseBlock(
    _ nativeBlock: HCLSyntax.Block, _ tokens: ItemTokens
  ) -> Trampoline<NodeCell> {
    .later {
      let block = Block()
      let children = block.children

      let leadNode = NodeCell(Comments(tokens.leadComments.tokens))
      block.leadCommentsNode = leadNode
      children.appendNode(leadNode)

      let type = tokens.item.partition(nativeBlock.typeRange)
      children.appendUnstructuredTokens(type.before.tokens)
      precondition(type.within.count == 1, "block type name is not exactly one token")
      let typeNode = NodeCell(Identifier(type.within.tokens[0]))
      block.typeNameNode = typeNode
      children.appendNode(typeNode)

      let labels = parseBlockLabels(nativeBlock, type.after)
      block.labelsNode = labels.within
      children.appendNode(labels.within)

      let openBrace = labels.after.partition(nativeBlock.openBraceRange)
      children.appendUnstructuredTokens(openBrace.before.tokens)
      block.openNode = children.appendUnstructuredTokens(openBrace.within.tokens)

      // The closing brace comes first, so that the body has its limits.
      // The body goes in before the closing brace and the tokens after it.
      let closeBrace = openBrace.after.partition(nativeBlock.closeBraceRange)
      return parseBody(nativeBlock.body, closeBrace.before).map { body in
        children.appendUnstructuredTokens(body.before.tokens)
        block.bodyNode = body.within
        children.appendNode(body.within)
        children.appendUnstructuredTokens(body.after.tokens)

        block.closeNode = children.appendUnstructuredTokens(closeBrace.within.tokens)

        children.appendUnstructuredTokens(closeBrace.after.tokens)
        if tokens.lineComments.count > 0 {
          // A block has no line comments, so they are stragglers too.
          children.appendUnstructuredTokens(tokens.lineComments.tokens)
        }
        children.appendUnstructuredTokens(tokens.newline.tokens)
        return NodeCell(block)
      }
    }
  }

  static func parseBlockLabels(
    _ nativeBlock: HCLSyntax.Block, _ from: InputTokens
  ) -> Partition<NodeCell> {
    let labels = BlockLabels()
    let children = labels.children

    var remaining = from
    var beforeAll = InputTokens()
    for (index, range) in nativeBlock.labelRanges.enumerated() {
      let parts = remaining.partition(range)
      remaining = parts.after
      if index == 0 {
        beforeAll = parts.before
      } else {
        children.appendUnstructuredTokens(parts.before.tokens)
      }
      let tokens = parts.within.tokens
      let label: NodeCell
      if tokens.count == 1 && tokens[0].type == .identifier {
        label = NodeCell(Identifier(tokens[0]))
      } else {
        label = NodeCell(Quoted(tokens))
      }
      labels.items.add(label)
      children.appendNode(label)
    }
    return Partition(before: beforeAll, within: NodeCell(labels), after: remaining)
  }

  static func parseExpression(
    _ nativeExpression: any HCLSyntax.Expression, _ from: InputTokens
  ) -> Trampoline<NodeCell> {
    .later {
      switch nativeExpression {
      case let call as HCLSyntax.FunctionCallExpression:
        return parseFunctionCallExpr(call, from)
      case let object as HCLSyntax.ObjectConstructorExpression:
        return parseObjectExpression(object, from)
      case let key as HCLSyntax.ObjectConstructorKeyExpression:
        return .value(parseObjectKeyExpression(key, from))
      case let template as HCLSyntax.TemplateExpression:
        return .value(parseTemplateExpr(template, from))
      case let tuple as HCLSyntax.TupleConstructorExpression:
        return parseTupleExpression(tuple, from)
      default:
        return .value(parseAnyExpression(nativeExpression, from))
      }
    }
  }

  /// Parses a function call expression:
  ///
  ///     FunctionCall = Identifier "(" arguments ")";
  ///     Arguments = (
  ///         () ||
  ///         (Expression ("," Expression)* ("," | "...")?)
  ///     );
  ///
  /// Lead and line comments stay as tokens with no structure.
  static func parseFunctionCallExpr(
    _ nativeExpression: HCLSyntax.FunctionCallExpression, _ from: InputTokens
  ) -> Trampoline<NodeCell> {
    .later {
      let call = FunctionCallExpression(name: nativeExpression.name)
      let children = call.children
      if nativeExpression.expandsLastArgument {
        call.expandsLastArgument = true
      }

      let start = from.partition(nativeExpression.startRange)
      children.appendUnstructuredTokens(start.before.tokens)
      children.appendUnstructuredTokens(start.within.tokens)
      var remaining = start.after

      return Trampoline.forEach(nativeExpression.arguments) { nativeArgument in
        let parts = remaining.partition(nativeArgument.range)
        remaining = parts.after
        children.appendUnstructuredTokens(parts.before.tokens)
        return parseExpression(nativeArgument, parts.within).map { argument in
          children.appendNode(argument)
          call.argumentNodes.add(argument)
        }
      }.map {
        let closing = remaining.partition(nativeExpression.range)
        children.appendUnstructuredTokens(closing.within.tokens)

        let expression = Expression()
        expression.wrap(call)
        return NodeCell(expression)
      }
    }
  }

  /// Parses an object constructor expression:
  ///
  ///     object = "{" (
  ///         (objectelem (( "," | Newline) objectelem)* ","?)?
  ///     ) "}";
  ///     objectelem = (Identifier | Expression) ("=" | ":") Expression;
  ///
  /// Lead and line comments stay as tokens with no structure.
  static func parseObjectExpression(
    _ nativeExpression: HCLSyntax.ObjectConstructorExpression, _ from: InputTokens
  ) -> Trampoline<NodeCell> {
    .later {
      let object = ObjectConstructorExpression()
      let children = object.children

      let start = from.partition(nativeExpression.startRange)
      children.appendUnstructuredTokens(start.before.tokens)
      children.appendUnstructuredTokens(start.within.tokens)
      var remaining = start.after

      return Trampoline.forEach(nativeExpression.items) { nativeItem in
        let item = ObjectConstructorItem()
        let value = ObjectConstructorValue()

        let nativeKey = nativeItem.keyExpression as! HCLSyntax.ObjectConstructorKeyExpression

        let keyParts = remaining.partition(nativeKey.range)
        item.children.appendUnstructuredTokens(keyParts.before.tokens)
        let keyNode = parseObjectKeyExpression(nativeKey, keyParts.within)
        item.keyNode = keyNode
        item.children.appendNode(keyNode)

        let valueParts = keyParts.after.partition(nativeItem.valueExpression.range)
        remaining = valueParts.after
        item.children.appendUnstructuredTokens(valueParts.before.tokens)
        return parseExpression(nativeItem.valueExpression, valueParts.within).map { valueNode in
          value.expressionNode = valueNode
          value.children.appendNode(valueNode)
          item.valueNode = item.children.append(value)

          object.itemNodes.add(children.append(item))
        }
      }.map {
        let closing = remaining.partition(nativeExpression.range)
        children.appendUnstructuredTokens(closing.within.tokens)

        let expression = Expression()
        expression.wrap(object)
        return NodeCell(expression)
      }
    }
  }

  /// Parses the key of an object constructor item: a name or an
  /// expression. Here a quoted literal is the same as a name.
  static func parseObjectKeyExpression(
    _ nativeExpression: HCLSyntax.ObjectConstructorKeyExpression, _ from: InputTokens
  ) -> NodeCell {
    let key: ObjectConstructorKeyExpression
    switch nativeExpression.wrapped {
    case let traversal as HCLSyntax.ScopeTraversalExpression:
      // `hat = "derby"`: a key that is a name.
      // `bat.hat = "derby"`: a key that is an expression.
      if from.count == 1 {
        key = ObjectConstructorKeyExpression(NodeCell(Identifier(from.tokens[0])))
      } else {
        key = ObjectConstructorKeyExpression(parseAnyExpression(traversal, from))
      }
    case let template as HCLSyntax.TemplateExpression:
      // `"a hat" = "derby"`: an expression that wraps a quoted literal.
      key = ObjectConstructorKeyExpression(parseTemplateExpr(template, from))
    case let wrapped:
      // `(var.hat) = "derby"` and any other expression.
      key = ObjectConstructorKeyExpression(parseAnyExpression(wrapped, from))
    }

    // A key that the native syntax reads as a literal name has no
    // variables, even if it is parsed as an expression here.
    if nativeExpression.variables.isEmpty,
      let expression = key.wrapped?.content as? Expression
    {
      expression.absoluteTraversals.clear()
    }

    return NodeCell(key)
  }

  /// Parses a template expression. Only a string literal has structure
  /// here.
  static func parseTemplateExpr(
    _ nativeExpression: HCLSyntax.TemplateExpression, _ from: InputTokens
  ) -> NodeCell {
    guard nativeExpression.isStringLiteral else {
      return parseAnyExpression(nativeExpression, from)
    }
    let expression = Expression()
    expression.wrapped = expression.children.append(Quoted(from.tokens))
    return NodeCell(expression)
  }

  /// Parses a tuple constructor expression:
  ///
  ///     tuple = "[" (
  ///        (Expression (("," | Newline) Expression)* ","?)?
  ///     ) "]";
  ///
  /// Lead and line comments stay as tokens with no structure.
  static func parseTupleExpression(
    _ nativeExpression: HCLSyntax.TupleConstructorExpression, _ from: InputTokens
  ) -> Trampoline<NodeCell> {
    .later {
      let tuple = TupleConstructorExpression()
      let children = tuple.children

      let start = from.partition(nativeExpression.startRange)
      children.appendUnstructuredTokens(start.before.tokens)
      children.appendUnstructuredTokens(start.within.tokens)
      var remaining = start.after

      return Trampoline.forEach(nativeExpression.expressions) { nativeElement in
        let parts = remaining.partition(nativeElement.range)
        remaining = parts.after
        children.appendUnstructuredTokens(parts.before.tokens)
        return parseExpression(nativeElement, parts.within).map { element in
          children.appendNode(element)
          tuple.expressions.add(element)
        }
      }.map {
        let closing = remaining.partition(nativeExpression.range)
        children.appendUnstructuredTokens(closing.within.tokens)

        let expression = Expression()
        expression.wrap(tuple)
        return NodeCell(expression)
      }
    }
  }

  /// Parses an expression with no structure here other than its absolute
  /// traversals.
  static func parseAnyExpression(
    _ nativeExpression: any HCLSyntax.Expression, _ from: InputTokens
  ) -> NodeCell {
    let expression = Expression()
    let children = expression.children

    var remaining = from
    for nativeTraversal in nativeExpression.variables {
      let traversal = parseTraversal(nativeTraversal, remaining)
      children.appendUnstructuredTokens(traversal.before.tokens)
      children.appendNode(traversal.within)
      expression.absoluteTraversals.add(traversal.within)
      remaining = traversal.after
    }

    // The tokens that are not in a traversal belong to the expression. In
    // an expression with no traversals, that is all of them.
    children.appendUnstructuredTokens(remaining.tokens)

    return NodeCell(expression)
  }

  static func parseTraversal(
    _ nativeTraversal: HCLTraversal, _ from: InputTokens
  ) -> Partition<NodeCell> {
    let traversal = Traversal()
    let children = traversal.children
    let parts = from.partition(nativeTraversal.sourceRange)

    var remaining = parts.within
    func append(_ step: Partition<NodeCell>) {
      children.appendUnstructuredTokens(step.before.tokens)
      children.appendNode(step.within)
      traversal.steps.add(step.within)
      remaining = step.after
    }
    append(parseTraversalName(nativeTraversal.rootRange, remaining))
    for nativeStep in nativeTraversal.path {
      append(parseTraversalStep(nativeStep, remaining))
    }

    return Partition(before: parts.before, within: NodeCell(traversal), after: parts.after)
  }

  /// The name of the variable of a traversal, or an attribute step.
  private static func parseTraversalName(
    _ range: HCLRange, _ from: InputTokens
  ) -> Partition<NodeCell> {
    let step = TraversalNameStep()
    let parts = from.partition(range)
    step.nameNode = appendSingleToken(.identifier, of: parts.within, to: step.children) {
      Identifier($0)
    }
    return Partition(before: parts.before, within: NodeCell(step), after: parts.after)
  }

  static func parseTraversalStep(
    _ nativeStep: HCLTraversalStep, _ from: InputTokens
  ) -> Partition<NodeCell> {
    switch nativeStep {
    case .attribute(_, let range):
      return parseTraversalName(range, from)

    case .index(let key, _):
      let step = TraversalIndexStep()
      let children = step.children
      let parts = from.partition(nativeStep.sourceRange)
      let result = Partition(before: parts.before, within: NodeCell(step), after: parts.after)

      if let dot = parts.within.partitionIfPresent(.dot) {
        // The legacy index form, such as `a.0`.
        children.appendUnstructuredTokens(dot.before.tokens)
        children.appendUnstructuredTokens([dot.within])
        step.keyNode = appendSingleToken(.numberLiteral, of: dot.after, to: children) { Number($0) }
        return result
      }

      let openBracket = parts.within.partition(.openBracket)
      children.appendUnstructuredTokens(openBracket.before.tokens)
      children.appendUnstructuredTokens([openBracket.within])

      let closeBracket = openBracket.after.partition(.closeBracket)
      if key.type == .string {
        step.keyNode = children.append(Quoted(closeBracket.before.tokens))
      } else if key.type == .number {
        step.keyNode = appendSingleToken(.numberLiteral, of: closeBracket.before, to: children) {
          Number($0)
        }
      }
      children.appendUnstructuredTokens([closeBracket.within])
      children.appendUnstructuredTokens(closeBracket.after.tokens)
      return result

    case .splat:
      preconditionFailure("a traversal in source code has no splat step")
    }
  }

  /// Appends the tokens to the children, with a node for the first token of
  /// the type. It gives that node.
  private static func appendSingleToken(
    _ type: HCLSyntax.TokenType, of tokens: InputTokens, to children: NodeList,
    as makeNode: (Token) -> Node
  ) -> NodeCell {
    let parts = tokens.partition(type)
    children.appendUnstructuredTokens(parts.before.tokens)
    let node = children.append(makeNode(parts.within))
    children.appendUnstructuredTokens(parts.after.tokens)
    return node
  }

  /// Sorts native syntax nodes by the start of their ranges.
  static func sortNativeNodes(_ nodes: inout [any HCLSyntax.Node]) {
    nodes.sort { $0.range.start.byte < $1.range.start.byte }
  }

  /// Makes a sequence of writer tokens from native tokens. The result has
  /// the same number of tokens with the same indices, so the two sequences
  /// match by index.
  static func writerTokens(_ nativeTokens: [HCLSyntax.Token]) -> TokenSequence {
    var result: TokenSequence = []
    result.reserveCapacity(nativeTokens.count)
    var lastByteOffset = 0
    for token in nativeTokens {
      // The scanner takes spaces to be ASCII spaces, so the number of
      // bytes skipped is the number of spaces.
      result.append(
        Token(
          type: token.type, bytes: Array(token.bytes),
          spacesBefore: token.range.start.byte - lastByteOffset))
      lastByteOffset = token.range.end.byte
    }
    return result
  }

  /// The offsets in the tokens of the start and the end of the range, to
  /// split the tokens into those before, within and after the range:
  ///
  ///     let (start, end) = partitionTokens(tokens, range)
  ///     let before = tokens[..<start]
  ///     let within = tokens[start..<end]
  ///     let after = tokens[end...]
  ///
  /// The offsets are relative to the start of the slice. It works best
  /// when the range starts and ends at token boundaries, as a range from
  /// the scanner does. Otherwise the boundaries can be strange.
  ///
  /// The native tokens have the absolute positions. The writer tokens of
  /// ``writerTokens(_:)`` have the same indices, so the offsets split them
  /// too. The tokens must be in source order and must not overlap, as the
  /// tokens from the scanner are.
  static func partitionTokens(
    _ tokens: ArraySlice<HCLSyntax.Token>, _ range: HCLRange
  ) -> (start: Int, end: Int) {
    // A binary search finds the offsets, because the tokens are in source
    // order. Each level of nested input partitions the tokens of all the
    // levels inside it. With no tokens for the range, both offsets are at the
    // end. A range that goes past the last token ends at the end.
    let start = firstIndex(in: tokens, tokens.startIndex) {
      $0.range.start.byte >= range.start.byte
    }
    let end = firstIndex(in: tokens, start) { $0.range.start.byte >= range.end.byte }
    return (start - tokens.startIndex, end - tokens.startIndex)
  }

  /// The first index from `start` of a token that matches `predicate`, or
  /// the end index if there is none. The predicate must be false for some
  /// tokens and then true for the rest.
  private static func firstIndex(
    in tokens: ArraySlice<HCLSyntax.Token>, _ start: Int,
    where predicate: (HCLSyntax.Token) -> Bool
  ) -> Int {
    var low = start
    var high = tokens.endIndex
    while low < high {
      let middle = low + (high - low) / 2
      if predicate(tokens[middle]) {
        high = middle
      } else {
        low = middle + 1
      }
    }
    return low
  }

  /// The offset in the tokens where the lead comments start. The tokens
  /// come just before a construct that can have lead comments.
  ///
  /// Lead comments are whole lines of only comments, with no blank lines
  /// between. If there are none, the offset is the count of the tokens.
  static func partitionLeadCommentTokens(_ tokens: ArraySlice<HCLSyntax.Token>) -> Int {
    // A single-line comment includes its newline, so the comments are the
    // comment tokens at the end.
    var index = tokens.endIndex
    while index > tokens.startIndex && tokens[index - 1].type == .comment {
      index -= 1
    }
    return index - tokens.startIndex
  }

  /// The offset after the line comments and the offset after the newline,
  /// in the tokens just after a construct that can have a line comment.
  ///
  /// A line comment is a comment just after a construct, on the line where
  /// its tokens end. A single-line comment (`#` or `//`) includes its
  /// newline, so after one the two offsets are the same.
  static func partitionLineEndTokens(
    _ tokens: ArraySlice<HCLSyntax.Token>
  ) -> (afterComment: Int, afterNewline: Int) {
    for (offset, token) in tokens.enumerated() {
      if token.type != .comment {
        switch token.type {
        case .newline:
          return (offset, offset + 1)
        case .endOfFile:
          // The EOF is valid, but it must not be the newline, or an
          // appended item goes wrong.
          return (offset, offset)
        default:
          preconditionFailure("the end of a line has a token that is not a comment or a newline")
        }
      }
      if token.bytes.last == UInt8(ascii: "\n") {
        // The newline at the end of a single-line comment ends both the
        // comments and the line.
        return (offset + 1, offset + 1)
      }
    }
    return (tokens.count, tokens.count)
  }

  /// Scans the source with the native scanner and makes writer tokens. It
  /// ignores scan errors.
  static func lexConfiguration(_ source: [UInt8]) -> TokenSequence {
    let (tokens, _) = HCLSyntax.lexConfiguration(
      source, filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
    ).pair
    return writerTokens(tokens)
  }
}
