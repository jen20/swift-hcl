import Cty

extension HCLSyntax.Parser {
  /// A flat sequence of template tokens: literals, with any trimming
  /// already done, interpolations and directive markers. The template
  /// parser makes the syntax tree from it.
  func parseTemplateParts(_ end: TokenType) -> Parsed<TemplateParts> {
    .later { TemplateTokenReader(self, end: end).read() }
  }
}

/// The reader that makes template tokens from the tokens of the scanner, up
/// to the end token of the template.
private final class TemplateTokenReader {
  typealias Token = HCLSyntax.Token

  let parser: HCLSyntax.Parser
  let end: HCLSyntax.TokenType
  let startRange: HCLRange
  var endRange = HCLRange.unknown
  var parts: [TemplateToken] = []
  var diagnostics = HCLDiagnostics()

  /// Whether the last token was a closer such as `~}`, which trims the
  /// white space at the start of the literal after it.
  var trimsNextLiteral = false
  /// Whether the last token was a literal, which an opener such as `${~`
  /// trims at its end.
  var isAfterLiteral = false

  init(_ parser: HCLSyntax.Parser, end: HCLSyntax.TokenType) {
    self.parser = parser
    self.end = end
    startRange = parser.nextRange
  }

  func read() -> HCLSyntax.Parser.Parsed<TemplateParts> {
    Trampoline.loop {
      let token = self.parser.read()
      let trimsStart = self.trimsNextLiteral
      let isAfterLiteral = self.isAfterLiteral
      self.trimsNextLiteral = false
      self.isAfterLiteral = false

      switch token.type {
      case self.end:
        self.endRange = token.range
        return .value(false)
      case .stringLiteral, .quotedLiteral:
        self.addLiteral(token, trimmingStart: trimsStart)
        return .value(true)
      case .templateInterpolation, .templateControl:
        if isAfterLiteral && token.bytes.last == UInt8(ascii: "~") {
          self.trimLastLiteral()
        }
        let sequence =
          token.type == .templateInterpolation
          ? self.parseInterpolation(token) : self.parseDirective(token)
        return sequence.map { true }
      default:
        if !self.parser.recovery {
          self.diagnostics.append(
            .error(
              "Unterminated template string",
              detail: "No closing marker was found for the string.",
              subject: token.range, context: self.startRange.extended(to: token.range)))
        }
        self.endRange = self.parser.recover(self.end).range
        return .value(false)
      }
    }.map { self.finish() }
  }

  func finish() -> HCLResult<TemplateParts> {
    if parts.isEmpty {
      // A template with no content is an empty string, which is likely what
      // "" means in a configuration. Its range is the empty span after the
      // opening quote.
      parts.append(
        .literal(
          "",
          HCLRange(filename: startRange.filename, start: startRange.end, end: startRange.end)))
    }
    // The end token gives the template parser a position for the diagnostics
    // about unclosed directives.
    parts.append(.end(endRange))
    return HCLResult(
      TemplateParts(tokens: parts, range: startRange.extended(to: endRange)),
      diagnostics: diagnostics)
  }

  // MARK: Literals

  func addLiteral(_ token: Token, trimmingStart: Bool) {
    guard let (string, stringDiagnostics) = token.decodedString?.pair else {
      preconditionFailure("a literal token has text")
    }
    diagnostics.append(contentsOf: stringDiagnostics)
    parts.append(.literal(trimmingStart ? trimmingLeadingSpace(string) : string, token.range))
    isAfterLiteral = true
  }

  func trimLastLiteral() {
    guard case .literal(let value, let range) = parts.last else { return }
    parts[parts.count - 1] = .literal(trimmingTrailingSpace(value), range)
  }

  // MARK: Interpolations

  func parseInterpolation(_ open: Token) -> Trampoline<Void> {
    parser.pushIncludeNewlines(false)
    return parser.parseExpression().map { result in
      self.diagnostics.append(contentsOf: result.diagnostics)
      let close = self.parser.peek()
      self.closeSequence {
        unclosedInterpolationDiagnostic(close, startRange: self.startRange, end: self.end)
      }
      self.parts.append(.interpolation(result.value, open.range.extended(to: close.range)))
    }
  }

  /// Reads the closing brace of an interpolation or a directive. If another
  /// token is there, it adds the diagnostic and goes to the brace.
  func closeSequence(orReport diagnostic: () -> HCLDiagnostic) {
    let close = parser.peek()
    if close.type == .templateSequenceEnd {
      parser.read()
      trimsNextLiteral = close.bytes.first == UInt8(ascii: "~")
    } else {
      if !parser.recovery {
        diagnostics.append(diagnostic())
      }
      parser.recover(.templateSequenceEnd)
    }
    parser.popIncludeNewlines()
  }

  // MARK: Directives

  func parseDirective(_ open: Token) -> Trampoline<Void> {
    parser.pushIncludeNewlines(false)

    let keyword = parser.peek()
    guard keyword.type == .identifier else {
      return abandonDirective(
        "Invalid template directive",
        "A template directive keyword (\"if\", \"for\", etc) is expected at the beginning of a %{ sequence.",
        at: keyword.range, context: open.range.extended(to: keyword.range))
    }
    parser.read()

    switch keyword.keyword {
    case .if:
      return parser.parseExpression().map { condition in
        self.diagnostics.append(contentsOf: condition.diagnostics)
        self.finishDirective(keyword, from: open) { .if(condition.value, $0) }
      }
    case .for:
      return parseForDirective(keyword, from: open)
    case .else:
      finishDirective(keyword, from: open) { .endControl(.else, $0) }
    case .endif:
      finishDirective(keyword, from: open) { .endControl(.endIf, $0) }
    case .endfor:
      finishDirective(keyword, from: open) { .endControl(.endFor, $0) }
    default:
      let suggestion =
        didYouMean(keyword.text, in: ["if", "for", "else", "endif", "endfor"]) ?? ""
      return abandonDirective(
        "Invalid template control keyword",
        "\(quoteString(keyword.text)) is not a valid template control keyword.\(suggestion)",
        at: keyword.range, context: open.range.extended(to: keyword.range))
    }
    return .done
  }

  func parseForDirective(_ keyword: Token, from open: Token) -> Trampoline<Void> {
    func abandon(_ detail: String) -> Trampoline<Void> {
      abandonDirective("Invalid 'for' directive", detail, at: parser.peek().range)
    }

    guard parser.peek().type == .identifier else {
      return abandon("For directive requires variable name after 'for'.")
    }
    var keyName: String?
    var valueName = parser.read().text
    if parser.peek().type == .comma {
      parser.read()
      guard parser.peek().type == .identifier else {
        return abandon("For directive requires value variable name after comma.")
      }
      keyName = valueName
      valueName = parser.read().text
    }
    guard parser.peek().keyword == .in else {
      return abandon("For directive requires 'in' keyword after names.")
    }
    parser.read()

    return parser.parseExpression().map { [valueName, keyName] collection in
      self.diagnostics.append(contentsOf: collection.diagnostics)
      self.finishDirective(keyword, from: open) {
        .for(
          keyVariable: keyName, valueVariable: valueName, collection: collection.value, $0)
      }
    }
  }

  /// Adds the token for a directive, and reads its closing brace.
  func finishDirective(
    _ keyword: Token, from open: Token, _ makeToken: (HCLRange) -> TemplateToken
  ) {
    parts.append(makeToken(open.range.extended(to: parser.nextRange)))
    closeSequence {
      .error(
        "Extra characters in \(keyword.text) marker",
        detail: "Expected a closing brace to end the sequence, but found extra characters.",
        subject: parser.nextRange, context: startRange.extended(to: parser.nextRange))
    }
  }

  /// Gives up on a directive, and goes on with the token after it.
  func abandonDirective(
    _ summary: String, _ detail: String, at subject: HCLRange, context: HCLRange? = nil
  ) -> Trampoline<Void> {
    if !parser.recovery {
      diagnostics.append(.error(summary, detail: detail, subject: subject, context: context))
    }
    parser.recover(.templateSequenceEnd)
    parser.popIncludeNewlines()
    return .done
  }
}

/// The diagnostic for an interpolation sequence whose next token after the
/// expression is `close`, not a closing brace.
private func unclosedInterpolationDiagnostic(
  _ close: HCLSyntax.Token, startRange: HCLRange, end: HCLSyntax.TokenType
) -> HCLDiagnostic {
  switch close.type {
  case .endOfFile:
    return .error(
      "Unclosed template interpolation sequence",
      detail:
        "There is no closing brace for this interpolation sequence before the end of the file. This might be caused by incorrect nesting inside the given expression.",
      subject: startRange)
  case .colon:
    return .error(
      "Extra characters after interpolation expression",
      detail:
        "Template interpolation doesn't expect a colon at this location. Did you intend this to be a literal sequence to be processed as part of another language? If so, you can escape it by starting with \"$${\" instead of just \"${\".",
      subject: close.range, context: startRange.extended(to: close.range))
  default:
    if (close.type == .closeQuote || close.type == .openQuote) && end == .closeQuote {
      // An errant quote in an interpolation of a quoted template suggests
      // that the interpolation has no closing brace.
      return .error(
        "Unclosed template interpolation sequence",
        detail:
          "There is no closing brace for this interpolation sequence before the end of the quoted template. This might be caused by incorrect nesting inside the given expression.",
        subject: startRange)
    }
    return .error(
      "Extra characters after interpolation expression",
      detail:
        "Expected a closing brace to end the interpolation expression, but found extra characters.\n\nThis can happen when you include interpolation syntax for another language, such as shell scripting, but forget to escape the interpolation start token. If this is an embedded sequence for another language, escape it by starting with \"$${\" instead of just \"${\".",
      subject: close.range, context: startRange.extended(to: close.range))
  }
}
