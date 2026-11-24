import Cty
import HCL

extension HCLWrite {
  /// The content of an object constructor expression, such as
  /// `{ hat = "derby", (cat) = "calico" }`.
  public final class ObjectConstructorExpression: Node, VariableSource {
    var itemNodes = NodeSet()

    override init() {}

    /// The items of the object constructor, in order.
    public var items: [ObjectConstructorItem] {
      itemNodes.list().map { $0.content(as: ObjectConstructorItem.self) }
    }

    /// The item whose key is `key`, or nil if there is none.
    ///
    /// Only an item whose key is a name or a quoted string literal can
    /// match. The two forms are the same. An item whose key comes from a
    /// variable or another expression never matches.
    ///
    /// In `{ hat = "derby", "bat" = "cricket", (cat) = "calico" }`,
    /// `item(for: "hat")` and `item(for: "bat")` find their items, but no
    /// key finds the cat.
    public func item(for key: String) -> ObjectConstructorItem? {
      for node in itemNodes.list() {
        if let item = node.content as? ObjectConstructorItem, item.key.hasName(key) {
          return item
        }
      }
      return nil
    }

    /// The value of the item whose key is `key`, or nil if there is none.
    /// The keys match as in ``item(for:)``.
    public func value(for key: String) -> Expression? {
      item(for: key)?.value
    }

    /// Replaces the expression of the item with the key, or appends a new
    /// item to the end of the object. The expression must not be in the
    /// tree, or the program stops.
    ///
    /// A new item quotes its key if it is `for` or cannot be an identifier.
    /// In a single-line object it goes on the same line after a comma.
    /// Otherwise it goes on its own line before the closing brace. A value
    /// that ends in a heredoc ends its line, in place of a comma after it.
    ///
    /// Returns the item that changed or was added.
    @discardableResult
    public func setItem(_ key: String, expression: Expression) -> ObjectConstructorItem {
      expression.assertUnattached()
      if let item = item(for: key) {
        let value = item.valueContent
        value.expressionNode!.detach()
        value.expressionNode = value.children.append(expression)
        endLineAfterHeredoc(item)
        return item
      }
      let item = ObjectConstructorItem(key: key, value: expression)
      itemNodes.add(appendItem(item))
      endLineAfterHeredoc(item)
      return item
    }

    /// Inserts a newline after the value of the item if the value ends in
    /// the closing marker of a heredoc and no newline follows it. The
    /// marker must end its line, so `{ a = <<EOT…EOT }` does not parse.
    func endLineAfterHeredoc(_ item: ObjectConstructorItem) {
      guard let valueNode = item.valueNode,
        item.value.tokens.last?.type == .closeHeredoc
      else { return }
      // The next token is in the rest of the item, or in the nodes of the
      // object after the item, such as the start of the next item. The
      // stack holds the next node to visit at each level.
      var stack = [item.parent?.after, valueNode.after].compactMap { $0 }
      while let node = stack.popLast() {
        if let after = node.after {
          stack.append(after)
        }
        if let leaf = node.content.leafTokens {
          guard let token = leaf.first else { continue }
          if token.type == .newline {
            return
          }
          if token.type == .comma, let list = node.content as? TokenList {
            // An object needs no comma after an item that ends its line,
            // and a line cannot start with one, so a newline replaces it.
            list.content[0] = HCLWrite.newlineToken()
            return
          }
          break
        } else if let first = node.content.children.first {
          stack.append(first)
        }
      }
      if let after = valueNode.after {
        item.children.insert(before: after, TokenList([HCLWrite.newlineToken()]))
      } else {
        item.children.append(TokenList([HCLWrite.newlineToken()]))
      }
    }

    /// Replaces the expression of the item with the key, or appends a new
    /// item to the end of the object, with the tokens as they are as the
    /// expression.
    ///
    /// The tokens are not checked, as in ``Expression/init(rawTokens:)``.
    /// Prefer ``setItem(_:value:)`` or ``setItem(_:traversal:)``.
    @discardableResult
    public func setItem(_ key: String, rawTokens tokens: TokenSequence) -> ObjectConstructorItem {
      setItem(key, expression: Expression(rawTokens: tokens))
    }

    /// Replaces the expression of the item with the key, or appends a new
    /// item to the end of the object, with the traversal.
    @discardableResult
    public func setItem(_ key: String, traversal: HCLTraversal) -> ObjectConstructorItem {
      setItem(key, expression: Expression(traversal))
    }

    /// Replaces the expression of the item with the key, or appends a new
    /// item to the end of the object, with the value as a literal. Use
    /// ``setItem(_:traversal:)`` for a reference to a variable.
    ///
    /// - Throws: A `CtyPathError` if source code cannot represent the value.
    ///   See ``TokenSequence/init(literal:)``.
    @discardableResult
    public func setItem(
      _ key: String, value: CtyValue
    ) throws(CtyPathError) -> ObjectConstructorItem {
      setItem(key, expression: try Expression(literal: value))
    }

    /// Inserts a new item at the end of the object, with the separators
    /// that the layout of the object needs, and returns its node.
    ///
    /// The separators and comments after the last item on its line, such as
    /// a trailing comma or a line comment, stay with that item. In an
    /// object on more than one line, the content of the lines after it,
    /// such as a comment before the closing brace, stays with the brace.
    func appendItem(_ item: ObjectConstructorItem) -> NodeCell {
      guard let tail = children.last, let tailTokens = tail.content as? TokenList,
        let lastToken = tailTokens.tokens.last, lastToken.type == .closeBrace
      else {
        // The parser does not make this shape, so make no layout choices.
        return children.insert(before: children.last, item)
      }
      let tokens = tailTokens.tokens

      // Split the tokens after the last item into those that stay with it
      // and those that stay with the brace. The new item goes between.
      var head = TokenSequence(tokens.dropLast())
      var brace: TokenSequence = [lastToken]
      let tokensBefore = tail.before?.content.tokens ?? []

      if isSingleLine() {
        let previous = head.isEmpty ? tokensBefore : head
        if items.count > 0 && previous.last?.type != .comma {
          head.append(Token(type: .comma, bytes: [UInt8(ascii: ",")]))
        }
      } else {
        if HCLWrite.endsLine(tokensBefore) {
          // Already at the start of a line, such as after an item added
          // before, so all the rest stays with the brace.
          head = []
          brace = tokens
        } else if let index = HCLWrite.firstLineBreak(head) {
          head = TokenSequence(tokens[...index])
          brace = TokenSequence(tokens[(index + 1)...])
        } else {
          // The brace is on the line of the last item or of the open brace,
          // so the new item needs a line of its own.
          head.append(HCLWrite.newlineToken())
        }
        item.children.appendUnstructuredTokens([HCLWrite.newlineToken()])
      }

      var braceNode = tail
      if !head.isEmpty {
        tailTokens.content = head
        braceNode = children.append(TokenList(brace))
      }
      return children.insert(before: braceNode, item)
    }

    /// Whether no separator directly in the braces of the object breaks
    /// the line. A line break in the key or the value of an item, such as in
    /// a nested object on more than one line, does not count.
    func isSingleLine() -> Bool {
      var node = children.first
      while let current = node {
        switch current.content {
        case let tokens as TokenList:
          if HCLWrite.firstLineBreak(tokens.tokens) != nil {
            return false
          }
        case let item as ObjectConstructorItem:
          var itemNode = item.children.first
          while let child = itemNode {
            if let tokens = child.content as? TokenList,
              HCLWrite.firstLineBreak(tokens.tokens) != nil
            {
              return false
            }
            itemNode = child.after
          }
        default:
          break
        }
        node = current.after
      }
      return true
    }

    func variableExpressions() -> [Expression] {
      var result: [Expression] = []
      for node in itemNodes.list() {
        guard let item = node.content as? ObjectConstructorItem else { continue }
        let key = item.keyNode!.content(as: ObjectConstructorKeyExpression.self)
        if let expression = key.wrapped?.content as? Expression {
          result.append(expression)
        }
        result.append(item.valueNode!.content(as: ObjectConstructorValue.self).expression)
      }
      return result
    }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      itemNodes.takeChildren(into: &stack)
    }
  }

  /// One item of an object constructor expression: a key and a value.
  public final class ObjectConstructorItem: Node {
    var keyNode: NodeCell?
    var valueNode: NodeCell?

    override init() {}

    /// A new item with the key and the value, which must not be in the
    /// tree.
    convenience init(key: String, value: Expression) {
      self.init()
      value.assertUnattached()
      keyNode = children.append(ObjectConstructorKeyExpression(HCLWrite.newObjectConsKeyNode(key)))
      children.appendUnstructuredTokens([Token(type: .equal, bytes: [UInt8(ascii: "=")])])
      let valueContent = ObjectConstructorValue()
      valueNode = children.append(valueContent)
      valueContent.expressionNode = valueContent.children.append(value)
    }

    /// The key of the item.
    public var key: ObjectConstructorKeyExpression {
      keyNode!.content(as: ObjectConstructorKeyExpression.self)
    }

    /// The expression of the value of the item.
    public var value: Expression { valueContent.expression }

    var valueContent: ObjectConstructorValue {
      valueNode!.content(as: ObjectConstructorValue.self)
    }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      for node in [keyNode, valueNode] {
        if let node { stack.append(node) }
      }
      keyNode = nil
      valueNode = nil
    }
  }

  /// The key of an object constructor item. It wraps a name or an
  /// expression.
  public final class ObjectConstructorKeyExpression: Node, UnwrapNode {
    var wrapped: NodeCell?

    init(_ wrapped: NodeCell) {
      self.wrapped = wrapped
      super.init()
      children.appendNode(wrapped)
    }

    func unwrap() -> NodeCell? {
      wrapped
    }

    /// The key, if it is an identifier or a quoted string literal. It is
    /// `nil` for any other expression.
    public var name: String? {
      if let node = HCLWrite.unwrap(wrapped, until: Identifier.self) {
        return node.content(as: Identifier.self).name
      }
      if let node = HCLWrite.unwrap(wrapped, until: Quoted.self) {
        return node.content(as: Quoted.self).value
      }
      return nil
    }

    func hasName(_ name: String) -> Bool { self.name == name }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      if let wrapped {
        stack.append(wrapped)
        self.wrapped = nil
      }
    }
  }

  /// The identifier or quoted string node for a new item key.
  static func newObjectConsKeyNode(_ key: String) -> NodeCell {
    if canWriteBareObjectKey(key) {
      return NodeCell(Identifier(newIdentifierToken(key)))
    }
    let expression = Expression()
    expression.wrap(Quoted(quotedStringTokens(key)))
    return NodeCell(expression)
  }

  static func newlineToken() -> Token {
    Token(type: .newline, bytes: [UInt8(ascii: "\n")])
  }

  /// Whether the token ends a line. A line comment has its newline.
  static func isLineBreak(_ token: Token) -> Bool {
    switch token.type {
    case .newline: true
    case .comment: token.bytes.last == UInt8(ascii: "\n")
    default: false
    }
  }

  static func endsLine(_ tokens: TokenSequence) -> Bool {
    tokens.last.map(isLineBreak) ?? false
  }

  /// The index of the first token that ends a line, or nil if there is
  /// none.
  static func firstLineBreak(_ tokens: TokenSequence) -> Int? {
    tokens.firstIndex(where: isLineBreak)
  }

  /// The expression of an object constructor item.
  final class ObjectConstructorValue: Node {
    var expressionNode: NodeCell?

    override init() {}

    /// The expression of the value.
    var expression: Expression {
      expressionNode!.content(as: Expression.self)
    }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      if let expressionNode {
        stack.append(expressionNode)
        self.expressionNode = nil
      }
    }
  }
}
