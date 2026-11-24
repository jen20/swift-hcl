import Cty

extension HCLSyntax.Parser {
  /// Parses the traversal steps, indexes and splats after an expression.
  func parseExpressionTraversals(_ from: any Expression) -> Parsed<any Expression> {
    TraversalParser(self, from: from).parse()
  }
}

/// The parse of what follows one expression: `.name`, `[index]`, `.*` and
/// `[*]`.
private final class TraversalParser {
  typealias Expression = HCLSyntax.Expression
  typealias Token = HCLSyntax.Token

  let parser: HCLSyntax.Parser
  /// The expression at the start.
  let start: any Expression
  /// The expression so far, without the steps in `pending`.
  var result: any Expression
  /// The traversal steps that follow `result` and are not in a node yet,
  /// and the range of the last one. The nodes are immutable, so the steps
  /// go into one new node when the parser needs the expression.
  var pending: HCLRelativeTraversal = []
  var pendingEnd = HCLRange.unknown
  var diagnostics = HCLDiagnostics()

  init(_ parser: HCLSyntax.Parser, from start: any Expression) {
    self.parser = parser
    self.start = start
    self.result = start
  }

  func parse() -> HCLSyntax.Parser.Parsed<any Expression> {
    Trampoline.loop {
      switch self.parser.peek().type {
      case .dot:
        self.parseAfterDot(self.parser.read())
        return .value(true)
      case .openBracket:
        let open = self.parser.read()
        let index =
          self.parser.peek().type == .star
          ? self.parseFullSplat(open: open) : self.parseIndex(open: open)
        return index.map { true }
      default:
        return .value(false)
      }
    }
    .map { HCLResult(self.expression(), diagnostics: self.diagnostics) }
  }

  /// The expression so far, with the pending steps.
  func expression() -> any Expression {
    if !pending.isEmpty {
      result = makeRelativeTraversal(result, pending, pendingEnd)
      pending = []
    }
    return result
  }

  func append(_ step: HCLTraversalStep) {
    pending.append(step)
    pendingEnd = step.sourceRange
  }

  // MARK: After a dot

  func parseAfterDot(_ dot: Token) {
    let next = parser.peek()
    switch next.type {
    case .identifier:
      append(attributeStep(after: dot))

    case .numberLiteral:
      append(
        legacyIndexStep(
          after: dot, advice: "Use the proper index syntax instead", errorRange: next.range))

    case .star:
      parseAttributeSplat(after: dot)

    default:
      diagnostics.append(Self.missingAttributeName(at: next.range))
      // The parser is now in a bad place, so the next items are likely to
      // parse wrongly until something resynchronizes.
      //
      // The syntax error expression gives the caller more about the invalid
      // expression, for example for completion after a dot in an editor.
      pending = []
      result = HCLSyntax.SyntaxErrorExpression(
        placeholder: .dynamic, parseDiagnostics: diagnostics,
        range: start.range.extended(to: dot.range))
      parser.setRecovery()
    }
  }

  func attributeStep(after dot: Token) -> HCLTraversalStep {
    let name = parser.read()
    return .attribute(name.text, range: dot.range.extended(to: name.range))
  }

  /// Parses a number after a dot, which is an old way to write an index.
  /// Terraform configurations use it.
  func legacyIndexStep(
    after dot: Token, advice: String, errorRange: HCLRange
  ) -> HCLTraversalStep {
    let token = parser.read()
    let range = dot.range.extended(to: token.range)

    // Two indexes in a row, such as foo.0.1.baz, are ambiguous, because 0.1
    // is also a fraction. Lists of lists are rare, so this is an error that
    // says what to write.
    let parts = token.text.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
    if parts.count == 2 {
      diagnostics.append(
        .error(
          "Invalid legacy index syntax",
          detail:
            "When using the legacy index syntax, chaining two indexes together is not permitted. \(advice), like [\(parts[0])][\(parts[1])].",
          subject: errorRange))
      return .index(.dynamic, range: range)
    }

    let (number, numberDiagnostics) = parser.numberLitValue(token).pair
    diagnostics.append(contentsOf: numberDiagnostics)
    return .index(number, range: range)
  }

  /// Parses `.*` and the steps after it. It works like `[*]`, but only
  /// attributes and old indexes can follow it.
  func parseAttributeSplat(after dot: Token) {
    let marker = parser.read()
    let markerRange = dot.range.extended(to: marker.range)
    var steps: HCLRelativeTraversal = []
    let firstRange = parser.nextRange
    while parser.peek().type == .dot {
      let dot = parser.read()
      let next = parser.peek()
      switch next.type {
      case .numberLiteral:
        steps.append(
          legacyIndexStep(
            after: dot,
            advice: "Use the proper index syntax with a full splat expression [*] instead",
            errorRange: marker.range))
      case .identifier:
        steps.append(attributeStep(after: dot))
      default:
        if !parser.recovery {
          diagnostics.append(
            next.type == .star
              ? .error(
                "Nested splat expression not allowed",
                detail:
                  "A splat expression (*) cannot be used inside another attribute-only splat expression.",
                subject: next.range)
              : Self.missingAttributeName(at: marker.range))
        }
        parser.setRecovery()
        // Parsing goes on with the next step, without a splat expression.
        return
      }
    }

    let end = steps.last?.sourceRange ?? marker.range
    let item = HCLSyntax.AnonymousSymbolExpression(range: markerRange)
    let each: any Expression =
      steps.isEmpty
      ? item
      : HCLSyntax.RelativeTraversalExpression(
        source: item, traversal: steps, range: firstRange.extended(to: end))
    result = HCLSyntax.SplatExpression(
      source: expression(), each: each, item: item, isAttributeOnly: true,
      range: start.range.extended(to: end), markerRange: markerRange)
  }

  static func missingAttributeName(at range: HCLRange) -> HCLDiagnostic {
    .error(
      "Invalid attribute name",
      detail: "An attribute name is required after a dot.",
      subject: range)
  }

  // MARK: In brackets

  /// Parses `[*]` and the steps after it, which apply to each element.
  func parseFullSplat(open: Token) -> Trampoline<Void> {
    parser.read()  // eat star
    var close = parser.read()
    if close.type != .closeBracket && !parser.recovery {
      diagnostics.append(
        .error(
          "Missing close bracket on splat index",
          detail:
            "The star for a full splat operator must be immediately followed by a closing bracket (\"]\").",
          subject: close.range))
      close = parser.recover(.closeBracket)
    }
    let markerRange = open.range.extended(to: close.range)
    // This stands for each element of the source.
    let item = HCLSyntax.AnonymousSymbolExpression(range: markerRange)
    let source = expression()
    return parser.parseExpressionTraversals(item).map { parsed in
      let (each, eachDiagnostics) = parsed.pair
      self.diagnostics.append(contentsOf: eachDiagnostics)
      self.result = HCLSyntax.SplatExpression(
        source: source, each: each, item: item,
        range: self.start.range.extended(to: each.range), markerRange: markerRange)
    }
  }

  /// Parses an index. It is a traversal step if the key is constant.
  func parseIndex(open: Token) -> Trampoline<Void> {
    parser.pushIncludeNewlines(false)  // arbitrary newlines allowed in brackets
    return parser.parseExpression().map { parsed in
      let (key, keyDiagnostics) = parsed.pair
      self.diagnostics.append(contentsOf: keyDiagnostics)
      let close = self.closeIndex(afterError: keyDiagnostics.hasErrors)
      self.parser.popIncludeNewlines()

      let range = open.range.extended(to: close.range)
      if let literal = key as? HCLSyntax.LiteralValueExpression {
        self.append(.index(literal.value, range: range))
      } else if let template = key as? HCLSyntax.TemplateExpression, template.isStringLiteral {
        self.append(.index(template.evaluate().value, range: range))
      } else {
        self.result = HCLSyntax.IndexExpression(
          collection: self.expression(), key: key, range: self.start.range.extended(to: range),
          openRange: open.range, bracketRange: range)
      }
    }
  }

  /// Reads the closing bracket of an index.
  func closeIndex(afterError: Bool) -> Token {
    if parser.recovery && afterError {
      return parser.recover(.closeBracket)
    }
    let close = parser.read()
    guard close.type != .closeBracket && !parser.recovery else { return close }
    diagnostics.append(
      .error(
        "Missing close bracket on index",
        detail: "The index operator must end with a closing bracket (\"]\").",
        subject: close.range))
    return parser.recover(.closeBracket)
  }
}

/// The expression with the traversal steps added, which end at `end`. A
/// traversal expression becomes a new traversal expression with the steps
/// added to its own. Any other expression becomes the source of a new
/// relative traversal.
private func makeRelativeTraversal(
  _ expression: any HCLSyntax.Expression, _ steps: HCLRelativeTraversal, _ end: HCLRange
) -> any HCLSyntax.Expression {
  switch expression {
  case let scope as HCLSyntax.ScopeTraversalExpression:
    return HCLSyntax.ScopeTraversalExpression(
      traversal: scope.traversal.appending(contentsOf: steps),
      range: scope.range.extended(to: end))
  case let relative as HCLSyntax.RelativeTraversalExpression:
    return HCLSyntax.RelativeTraversalExpression(
      source: relative.source, traversal: relative.traversal + steps,
      range: relative.range.extended(to: end))
  default:
    return HCLSyntax.RelativeTraversalExpression(
      source: expression, traversal: steps,
      range: expression.range.extended(to: end))
  }
}
