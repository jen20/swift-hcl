import Cty

extension HCLSyntax.Parser {
  func parseObjectConstructor() -> Parsed<any Expression> {
    .later {
      let open = self.read()
      precondition(open.type == .openBrace, "the next token is not an open brace")

      // A for expression does not care about newlines, though an object
      // constructor does. So newlines stay out while the parser looks for
      // the keyword.
      self.pushIncludeNewlines(false)
      let isFor = self.peek().keyword == .for
      self.popIncludeNewlines()
      if isFor {
        return self.finishParsingForExpression(open: open)
      }

      self.pushIncludeNewlines(true)
      return ObjectConstructorParser(self, open: open).parse().map { result in
        self.popIncludeNewlines()
        return result
      }
    }
  }
}

/// The parse of one object constructor expression, after its brace.
private final class ObjectConstructorParser {
  typealias Expression = HCLSyntax.Expression
  typealias Token = HCLSyntax.Token

  let parser: HCLSyntax.Parser
  let open: Token
  var items: [HCLSyntax.ObjectConstructorItem] = []
  var diagnostics = HCLDiagnostics()
  /// The range stays unknown if no closing brace turns up.
  var closeRange = HCLRange.unknown

  init(_ parser: HCLSyntax.Parser, open: Token) {
    self.parser = parser
    self.open = open
  }

  func parse() -> HCLSyntax.Parser.Parsed<any Expression> {
    Trampoline.loop {
      switch self.parser.peek().type {
      case .newline:
        self.parser.read()
        return .value(true)
      case .closeBrace:
        self.closeRange = self.parser.read().range
        return .value(false)
      default:
        return self.parseItem()
      }
    }.map {
      HCLResult(
        HCLSyntax.ObjectConstructorExpression(
          items: self.items, range: self.open.range.extended(to: self.closeRange),
          openRange: self.open.range),
        diagnostics: self.diagnostics)
    }
  }

  /// Parses one item and the separator after it. It gives whether another
  /// item can follow.
  func parseItem() -> Trampoline<Bool> {
    // Parentheses around a key make it an expression, not a bare name.
    let isParenthesized = parser.peek().type == .openParen
    return parser.parseExpression().then { key in
      self.diagnostics.append(contentsOf: key.diagnostics)
      if self.parser.recovery && key.diagnostics.hasErrors {
        // A parse error likely left the peeker in a strange place.
        return .value(self.stop())
      }
      guard self.readAssignment() else { return .value(self.stop()) }

      return self.parser.parseExpression().map { value in
        self.diagnostics.append(contentsOf: value.diagnostics)
        // The wrapper makes a bare name a string, not a reference.
        self.items.append(
          HCLSyntax.ObjectConstructorItem(
            keyExpression: HCLSyntax.ObjectConstructorKeyExpression(
              wrapped: key.value, isParenthesized: isParenthesized),
            valueExpression: value.value))
        if self.parser.recovery && value.diagnostics.hasErrors {
          return self.stop()
        }
        return self.readSeparator()
      }
    }
  }

  /// Goes to the end of the expression after an error. It gives `false`,
  /// because no other item can follow.
  func stop() -> Bool {
    closeRange = parser.recover(.closeBrace).range
    return false
  }

  /// Reads the equals sign or the colon between a key and a value, or adds
  /// an error if it is missing.
  func readAssignment() -> Bool {
    let next = parser.peek()
    if next.type == .equal || next.type == .colon {
      parser.read()
      return true
    }
    if parser.recovery { return false }
    switch next.type {
    case .newline, .comma:
      report(
        "Missing attribute value",
        "Expected an attribute value, introduced by an equals sign (\"=\").", at: next)
    case .identifier:
      // Likely a missing equals sign before a reference. But an attribute
      // name with a period and then a digit, valid in HCL 1, as in
      // foo1.2_bar = "baz", also gets here, so the message has a hint for
      // that.
      report(
        "Missing key/value separator",
        "Expected an equals sign (\"=\") to mark the beginning of the attribute value. If you intended to give an attribute name that contains periods or spaces, write the name in quotes to create a string literal.",
        at: next)
    case .endOfFile:
      reportEndOfFile()
    default:
      report(
        "Missing key/value separator",
        "Expected an equals sign (\"=\") to mark the beginning of the attribute value.", at: next)
    }
    return false
  }

  /// Reads the closing brace, or the comma or newline before another item.
  /// It gives whether another item can follow.
  func readSeparator() -> Bool {
    let next = parser.peek()
    switch next.type {
    case .closeBrace:
      closeRange = parser.read().range
      return false
    case .comma, .newline:
      parser.read()
      return true
    case _ where parser.recovery:
      break
    case .endOfFile:
      reportEndOfFile()
    default:
      report(
        "Missing attribute separator",
        "Expected a newline or comma to mark the beginning of the next attribute.", at: next)
    }
    return stop()
  }

  func report(_ summary: String, _ detail: String, at token: Token) {
    diagnostics.append(
      .error(
        summary, detail: detail, subject: token.range,
        context: open.range.extended(to: token.range)))
  }

  func reportEndOfFile() {
    diagnostics.append(
      .error(
        "Unterminated object constructor expression",
        detail:
          "There is no corresponding closing brace before the end of the file. This may be caused by incorrect brace nesting elsewhere in this file.",
        subject: open.range))
  }
}
