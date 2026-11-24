import Cty

extension HCLSyntax.Parser {
  /// An absolute traversal that takes all of the tokens that are left.
  /// There is no recovery, since a traversal is not part of a larger
  /// program.
  func parseTraversalAbs() -> HCLResult<HCLTraversal?> {
    parseTraversal(allowSplats: false)
  }

  /// Like ``parseTraversalAbs()``, but a splat in brackets (`[*]`) is
  /// allowed, which makes a traversal pattern. A splat after a dot (`.*`)
  /// is not.
  func parseTraversalAbsPattern() -> HCLResult<HCLTraversal?> {
    parseTraversal(allowSplats: true)
  }

  private func parseTraversal(allowSplats: Bool) -> HCLResult<HCLTraversal?> {
    var diagnostics = HCLDiagnostics()

    // An absolute traversal always starts with a variable name.
    let variableToken = read()
    guard variableToken.type == .identifier else {
      diagnostics.append(
        .error(
          "Variable name required",
          detail: "Must begin with a variable name.",
          subject: variableToken.range))
      return HCLResult(nil, diagnostics: diagnostics)
    }

    var traversal = HCLTraversal(
      variableToken.text, range: variableToken.range)

    /// Adds the index step with the key, after the closing bracket. It
    /// gives false if there are errors, and then the parse stops.
    func indexStep(_ open: Token, _ key: CtyValue) -> Bool {
      let close = read()
      if close.type != .closeBracket {
        diagnostics.append(
          .error(
            "Unclosed index brackets",
            detail: "Index key must be followed by a closing bracket.",
            subject: close.range,
            context: open.range.extended(to: close.range)))
      }
      traversal.path.append(.index(key, range: open.range.extended(to: close.range)))
      return !diagnostics.hasErrors
    }

    while true {
      let next = peek()

      switch next.type {
      case .endOfFile:
        return HCLResult(traversal, diagnostics: diagnostics)

      case .dot:
        // Attribute access.
        let dot = read()
        let nameToken = read()
        guard nameToken.type == .identifier else {
          diagnostics.append(
            .error(
              "Attribute name required",
              detail: nameToken.type == .star
                ? "Splat expressions (.*) may not be used here."
                : "Dot must be followed by attribute name.",
              subject: nameToken.range,
              context: variableToken.range.extended(to: nameToken.range)))
          return HCLResult(traversal, diagnostics: diagnostics)
        }
        traversal.path.append(
          .attribute(
            nameToken.text,
            range: dot.range.extended(to: nameToken.range)))

      case .openBracket:
        // Index.
        let open = read()
        let next = peek()

        switch next.type {
        case .numberLiteral:
          let token = read()
          let (number, numberDiagnostics) = numberLitValue(token).pair
          diagnostics.append(contentsOf: numberDiagnostics)
          guard indexStep(open, number) else {
            return HCLResult(traversal, diagnostics: diagnostics)
          }

        case .openQuote:
          let ((string, _), stringDiagnostics) = parseQuotedStringLiteral().pair
          diagnostics.append(contentsOf: stringDiagnostics)
          guard indexStep(open, .string(string)) else {
            return HCLResult(traversal, diagnostics: diagnostics)
          }

        case .star where allowSplats:
          read()  // eat the star
          let close = read()
          if close.type != .closeBracket {
            diagnostics.append(
              .error(
                "Unclosed index brackets",
                detail: "Index key must be followed by a closing bracket.",
                subject: close.range,
                context: open.range.extended(to: close.range)))
          }
          traversal.path.append(.splat(range: open.range.extended(to: close.range)))
          if diagnostics.hasErrors {
            return HCLResult(traversal, diagnostics: diagnostics)
          }

        default:
          if next.type == .star {
            diagnostics.append(
              .error(
                "Attribute name required",
                detail: "Splat expressions ([*]) may not be used here.",
                subject: next.range,
                context: variableToken.range.extended(to: next.range)))
          } else {
            diagnostics.append(
              .error(
                "Index value required",
                detail: "Index brackets must contain either a literal number or a literal string.",
                subject: next.range,
                context: variableToken.range.extended(to: next.range)))
          }
          return HCLResult(traversal, diagnostics: diagnostics)
        }

      default:
        diagnostics.append(
          .error(
            "Invalid character",
            detail: "Expected an attribute access or an index operator.",
            subject: next.range,
            context: variableToken.range.extended(to: next.range)))
        return HCLResult(traversal, diagnostics: diagnostics)
      }
    }
  }
}
