import Cty

extension HCLSyntax.Parser {
  /// A for expression, from the `for` keyword after the opening bracket
  /// or brace.
  func finishParsingForExpression(open: Token) -> Parsed<any Expression> {
    .later {
      self.pushIncludeNewlines(false)
      return ForExpressionParser(self, open: open).parse().map { result in
        self.popIncludeNewlines()
        return result
      }
    }
  }
}

/// The parse of one for expression:
///
///     for key, value in collection : key => value... if condition
private final class ForExpressionParser {
  typealias Expression = HCLSyntax.Expression
  typealias Token = HCLSyntax.Token
  typealias Variables = (key: String?, value: String)
  typealias Results = (key: (any Expression)?, value: any Expression, ellipsis: Token?)

  /// The condition of an expression, which can have none.
  struct Condition {
    var expression: (any Expression)?
  }

  let parser: HCLSyntax.Parser
  let open: Token
  var diagnostics = HCLDiagnostics()

  var makesObject: Bool { open.type == .openBrace }
  var closeType: HCLSyntax.TokenType { makesObject ? .closeBrace : .closeBracket }

  init(_ parser: HCLSyntax.Parser, open: Token) {
    self.parser = parser
    self.open = open
  }

  func parse() -> HCLSyntax.Parser.Parsed<any Expression> {
    let introducer = parser.read()
    precondition(introducer.keyword == .for, "the next token is not the keyword 'for'")

    guard let variables = parseVariables() else { return .value(placeholder()) }
    return parseCollection().then { collection in
      guard let collection else { return .value(self.placeholder()) }
      return self.parseResults().then { results in
        guard let results else { return .value(self.placeholder()) }
        return self.parseCondition().map { condition in
          guard let condition else { return self.placeholder() }
          return self.finish(variables, collection, results, condition: condition.expression)
        }
      }
    }
  }

  /// The result after an error: an unknown value in the place of the whole
  /// expression.
  func placeholder() -> HCLResult<any Expression> {
    let close = parser.recover(closeType)
    return HCLResult(
      HCLSyntax.LiteralValueExpression(
        value: .dynamic, range: open.range.extended(to: close.range)),
      diagnostics: diagnostics)
  }

  /// Adds an error about the next token, unless the parser is still in
  /// recovery from an earlier one.
  func reportAtNextToken(_ detail: String) {
    if !parser.recovery {
      let next = parser.peek()
      report(detail, at: next.range, upTo: next.range)
    }
  }

  func report(_ detail: String, at subject: HCLRange, upTo end: HCLRange) {
    diagnostics.append(
      .error(
        "Invalid 'for' expression", detail: detail, subject: subject,
        context: open.range.extended(to: end)))
  }

  // MARK: Clauses
  //
  // Each function reads one clause. It gives nil after an error that makes
  // the rest of the expression unreliable.

  func parseVariables() -> Variables? {
    guard parser.peek().type == .identifier else {
      reportAtNextToken("For expression requires variable name after 'for'.")
      return nil
    }
    var variables: Variables = (key: nil, value: parser.read().text)

    if parser.peek().type == .comma {
      parser.read()  // eat comma
      guard parser.peek().type == .identifier else {
        reportAtNextToken("For expression requires value variable name after comma.")
        return nil
      }
      variables = (key: variables.value, value: parser.read().text)
    }

    guard parser.peek().keyword == .in else {
      reportAtNextToken("For expression requires the 'in' keyword after its name declarations.")
      return nil
    }
    parser.read()  // eat 'in' keyword
    return variables
  }

  func parseCollection() -> Trampoline<(any Expression)?> {
    parser.parseExpression().map { result in
      self.diagnostics.append(contentsOf: result.diagnostics)
      if self.parser.recovery && result.diagnostics.hasErrors { return nil }

      guard self.parser.peek().type == .colon else {
        self.reportAtNextToken("For expression requires a colon after the collection expression.")
        return nil
      }
      self.parser.read()  // eat colon
      return result.value
    }
  }

  /// Parses the key, if there is one, and the value.
  func parseResults() -> Trampoline<Results?> {
    parser.parseExpression().then { first in
      self.diagnostics.append(contentsOf: first.diagnostics)
      // Only a fat arrow after the first expression tells that it is a key.
      guard self.parser.peek().type == .fatArrow else {
        if self.parser.recovery && first.diagnostics.hasErrors { return .value(nil) }
        return .value((key: nil, value: first.value, ellipsis: self.readEllipsis()))
      }
      self.parser.read()  // eat the fat arrow
      return self.parser.parseExpression().map { second in
        self.diagnostics.append(contentsOf: second.diagnostics)
        if self.parser.recovery && (first.diagnostics.hasErrors || second.diagnostics.hasErrors) {
          return nil
        }
        return (key: first.value, value: second.value, ellipsis: self.readEllipsis())
      }
    }
  }

  func readEllipsis() -> Token? {
    parser.peek().type == .ellipsis ? parser.read() : nil
  }

  func parseCondition() -> Trampoline<Condition?> {
    guard parser.peek().keyword == .if else { return .value(Condition(expression: nil)) }
    parser.read()  // eat 'if' keyword
    return parser.parseExpression().map { result in
      self.diagnostics.append(contentsOf: result.diagnostics)
      if self.parser.recovery && result.diagnostics.hasErrors { return nil }
      return Condition(expression: result.value)
    }
  }

  /// Reads the closing bracket, and makes the expression from its parts.
  func finish(
    _ variables: Variables, _ collection: any Expression, _ results: Results,
    condition: (any Expression)?
  ) -> HCLResult<any Expression> {
    let close: Token
    if parser.peek().type == closeType {
      close = parser.read()
    } else {
      reportAtNextToken("Extra characters after the end of the 'for' expression.")
      close = parser.recover(closeType)
    }

    if makesObject {
      if results.key == nil {
        report(
          "Key expression is required when building an object.", at: results.value.range,
          upTo: close.range)
      }
    } else {
      if let key = results.key {
        report(
          "Key expression is not valid when building a tuple.", at: key.range, upTo: close.range)
      }
      if let ellipsis = results.ellipsis {
        report(
          "Grouping ellipsis (...) cannot be used when building a tuple.", at: ellipsis.range,
          upTo: close.range)
      }
    }

    return HCLResult(
      HCLSyntax.ForExpression(
        keyVariable: variables.key, valueVariable: variables.value,
        collectionExpression: collection, keyExpression: results.key,
        valueExpression: results.value, conditionExpression: condition,
        groupsValuesByKey: results.ellipsis != nil, range: open.range.extended(to: close.range),
        openRange: open.range, closeRange: close.range),
      diagnostics: diagnostics)
  }
}
