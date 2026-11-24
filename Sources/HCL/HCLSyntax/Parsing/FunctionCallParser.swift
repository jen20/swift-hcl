import Cty

extension HCLSyntax.Parser {
  /// A function call, from the token after the name: the opening
  /// parenthesis, or the double colon after a namespace.
  func finishParsingFunctionCall(_ name: Token) -> Parsed<any Expression> {
    .later {
      switch self.parseFunctionName(name) {
      case .failure(let error):
        self.recoverOver(.openParen)
        // This expression gives the caller the diagnostic in the tree too.
        let expression = HCLSyntax.SyntaxErrorExpression(
          placeholder: .dynamic, parseDiagnostics: [error], range: error.context ?? name.range)
        return .value(HCLResult(expression, diagnostics: [error]))
      case .success(let function):
        // Arbitrary newlines are allowed inside the parentheses.
        self.pushIncludeNewlines(false)
        return FunctionCallParser(self, function).parse().map { result in
          self.popIncludeNewlines()
          return result
        }
      }
    }
  }

  /// Parses the rest of the name of a function, and the opening
  /// parenthesis. Each part of a namespace has a double colon after it.
  private func parseFunctionName(_ name: Token) -> Result<CalledFunction, HCLDiagnostic> {
    var function = CalledFunction(name: name.text, nameRange: name.range, openRange: name.range)
    var next = read()
    while next.type == .doubleColon {
      let part = read()
      guard part.type == .identifier else {
        return .failure(
          .error(
            "Missing function name",
            detail:
              "Function scope resolution symbol :: must be followed by a function name in this scope.",
            subject: part.range,
            context: name.range.extended(to: part.range)))
      }
      // A name in a namespace is one string with :: between its parts.
      // FunctionCallExpression handles such names when it gives the
      // diagnostic of a missing function.
      function.name += "::" + part.text
      function.nameRange = name.range.extended(to: part.range)
      next = read()
    }
    guard next.type == .openParen else {
      return .failure(
        .error(
          "Missing open parenthesis",
          detail:
            "Function selector must be followed by an open parenthesis to begin the function call.",
          subject: next.range,
          context: name.range.extended(to: next.range)))
    }
    function.openRange = next.range
    return .success(function)
  }
}

/// The name of a function in a call, and the place of the parenthesis after
/// it.
private struct CalledFunction {
  var name: String
  var nameRange: HCLRange
  var openRange: HCLRange
}

/// The parse of the arguments of one function call.
private final class FunctionCallParser {
  let parser: HCLSyntax.Parser
  let function: CalledFunction
  var arguments: [any HCLSyntax.Expression] = []
  var expandsLastArgument = false
  var diagnostics = HCLDiagnostics()
  /// The range stays unknown if no closing parenthesis turns up.
  var closeRange = HCLRange.unknown

  init(_ parser: HCLSyntax.Parser, _ function: CalledFunction) {
    self.parser = parser
    self.function = function
  }

  func parse() -> HCLSyntax.Parser.Parsed<any HCLSyntax.Expression> {
    Trampoline.loop {
      // This is also the end after a comma that follows the last argument.
      if self.parser.peek().type == .closeParen {
        self.closeRange = self.parser.read().range
        return .value(false)
      }
      return self.parser.parseExpression().map { argument in
        self.arguments.append(argument.value)
        self.diagnostics.append(contentsOf: argument.diagnostics)
        if self.parser.recovery && argument.diagnostics.hasErrors {
          // A parse error in the argument likely left the peeker in a
          // strange place, so stop with the arguments so far.
          let recovered = self.parser.recover(.closeParen)
          if recovered.type == .closeParen {
            self.closeRange = recovered.range
          }
          return false
        }
        return self.readSeparator()
      }
    }.map {
      HCLResult(
        HCLSyntax.FunctionCallExpression(
          name: self.function.name, arguments: self.arguments,
          expandsLastArgument: self.expandsLastArgument, nameRange: self.function.nameRange,
          openParenRange: self.function.openRange, closeParenRange: self.closeRange),
        diagnostics: self.diagnostics)
    }
  }

  /// Reads the token after an argument. It gives whether another argument
  /// can follow.
  func readSeparator() -> Bool {
    let separator = parser.read()
    let callRange = function.nameRange.extended(to: separator.range)
    switch separator.type {
    case .comma:
      return true

    case .closeParen:
      closeRange = separator.range
      return false

    case .ellipsis:
      expandsLastArgument = true
      if parser.peek().type == .closeParen {
        closeRange = parser.read().range
        return false
      }
      if !parser.recovery {
        diagnostics.append(
          .error(
            "Missing closing parenthesis",
            detail:
              "An expanded function argument (with ...) must be immediately followed by closing parentheses.",
            subject: separator.range, context: callRange))
      }

    case .endOfFile:
      diagnostics.append(
        .error(
          "Unterminated function call",
          detail:
            "There is no closing parenthesis for this function call before the end of the file. This may be caused by incorrect parenthesis nesting elsewhere in this file.",
          subject: function.nameRange.extended(to: function.openRange)))

    default:
      diagnostics.append(
        .error(
          "Missing argument separator",
          detail: "A comma is required to separate each function argument from the next.",
          subject: separator.range, context: callRange))
    }
    closeRange = parser.recover(.closeParen).range
    return false
  }
}
