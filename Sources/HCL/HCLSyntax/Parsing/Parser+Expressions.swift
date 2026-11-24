import Cty

extension HCLSyntax.Parser {
  func parseExpression() -> Parsed<any Expression> {
    parseTernaryConditional()
  }

  /// The conditional operator behaves a little like a binary operator,
  /// whose symbol is an expression between two punctuation characters. The
  /// middle expression parses as if `?` and `:` were parentheses. The false
  /// result is right-associative, so that it behaves like the middle one
  /// for precedence.
  func parseTernaryConditional() -> Parsed<any Expression> {
    .later {
      let startRange = self.nextRange

      return self.parseBinaryOps(0).then { result in
        let (condition, conditionDiagnostics) = result.pair
        var diagnostics = conditionDiagnostics
        if self.recovery && conditionDiagnostics.hasErrors {
          return .value(HCLResult(condition, diagnostics: diagnostics))
        }

        guard self.peek().type == .question else {
          return .value(HCLResult(condition, diagnostics: diagnostics))
        }
        self.read()  // eat question mark

        return self.parseExpression().then { result in
          let (trueResult, trueDiagnostics) = result.pair
          diagnostics.append(contentsOf: trueDiagnostics)
          if self.recovery && trueDiagnostics.hasErrors {
            return .value(HCLResult(condition, diagnostics: diagnostics))
          }

          let colon = self.peek()
          guard colon.type == .colon else {
            diagnostics.append(
              .error(
                "Missing false expression in conditional",
                detail:
                  "The conditional operator (...?...:...) requires a false expression, delimited by a colon.",
                subject: colon.range,
                context: startRange.extended(to: colon.range)))
            return .value(HCLResult(condition, diagnostics: diagnostics))
          }
          self.read()  // eat colon

          return self.parseExpression().map { result in
            let (falseResult, falseDiagnostics) = result.pair
            diagnostics.append(contentsOf: falseDiagnostics)
            if self.recovery && falseDiagnostics.hasErrors {
              return HCLResult(condition, diagnostics: diagnostics)
            }

            let conditional = HCLSyntax.ConditionalExpression(
              condition: condition, trueResult: trueResult, falseResult: falseResult,
              range: startRange.extended(to: falseResult.range))
            return HCLResult(conditional, diagnostics: diagnostics)
          }
        }
      }
    }
  }

  /// The binary operators of the precedence groups from `level` on, then
  /// the terms that are their operands.
  func parseBinaryOps(_ level: Int) -> Parsed<any Expression> {
    .later {
      guard level < HCLSyntax.BinaryOperator.precedenceGroups.count else {
        // No operators are left, so this is a term.
        return self.parseExpressionWithTraversals()
      }
      let thisLevel = HCLSyntax.BinaryOperator.precedenceGroups[level]

      // The first operand of an operation, or a term on its own. Only the
      // token after it can tell.
      return self.parseBinaryOps(level + 1).then { result in
        let (first, firstDiagnostics) = result.pair
        var diagnostics = firstDiagnostics
        var lhs = first
        if self.recovery && firstDiagnostics.hasErrors {
          return .value(HCLResult(lhs, diagnostics: diagnostics))
        }

        // Operators of the same group combine from left to right:
        // a+b+c is (a+b)+c, not a+(b+c).
        var pendingOperator: HCLSyntax.BinaryOperator?
        var rhs: (any Expression)?
        var stoppedEarly = false
        return Trampoline.loop {
          guard let newOperator = thisLevel[self.peek().type] else {
            return .value(false)
          }

          // An operation from the previous round becomes the left operand.
          if let pendingOperator, let rhs {
            lhs = HCLSyntax.BinaryOperationExpression(
              lhs: lhs, operator: pendingOperator, rhs: rhs,
              range: lhs.range.extended(to: rhs.range))
          }

          pendingOperator = newOperator
          self.read()  // eat operator token
          return self.parseBinaryOps(level + 1).map { result in
            let (next, nextDiagnostics) = result.pair
            rhs = next
            diagnostics.append(contentsOf: nextDiagnostics)
            if self.recovery && nextDiagnostics.hasErrors {
              stoppedEarly = true
              return false
            }
            return true
          }
        }.map { _ in
          guard !stoppedEarly, let pendingOperator, let rhs else {
            return HCLResult(lhs, diagnostics: diagnostics)
          }
          let binary = HCLSyntax.BinaryOperationExpression(
            lhs: lhs, operator: pendingOperator, rhs: rhs,
            range: lhs.range.extended(to: rhs.range))
          return HCLResult(binary, diagnostics: diagnostics)
        }
      }
    }
  }

  func parseExpressionWithTraversals() -> Parsed<any Expression> {
    .later {
      self.parseExpressionTerm().then { result in
        let (term, diagnostics) = result.pair
        return self.parseExpressionTraversals(term).map { result in
          let (expression, moreDiagnostics) = result.pair
          return HCLResult(expression, diagnostics: diagnostics + moreDiagnostics)
        }
      }
    }
  }

  /// Parses an expression without the operators and the traversal steps
  /// after it.
  func parseExpressionTerm() -> Parsed<any Expression> {
    .later {
      switch self.peek().type {
      case .openParen: self.parseParentheses()
      case .numberLiteral: .value(self.parseNumber())
      case .identifier: self.parseNameOrCall()
      case .openQuote, .openHeredoc: self.parseTemplateExpression()
      case .minus, .bang: self.parseUnaryOperation()
      case .openBracket: self.parseTupleConstructor()
      case .openBrace: self.parseObjectConstructor()
      default: .value(self.missingExpression())
      }
    }
  }

  private func parseParentheses() -> Parsed<any Expression> {
    let open = read()
    pushIncludeNewlines(false)

    return parseExpression().map { result in
      var (expression, diagnostics) = result.pair
      defer { self.popIncludeNewlines() }
      if diagnostics.hasErrors {
        // Try to put the peeker after the closing parenthesis, so the next
        // parser has a chance to find a valid expression.
        self.recover(.closeParen)
        return HCLResult(expression, diagnostics: diagnostics)
      }

      let close = self.read()
      if close.type != .closeParen {
        diagnostics.append(
          .error(
            "Unbalanced parentheses",
            detail: "Expected a closing parenthesis to terminate the expression.",
            subject: close.range,
            context: open.range.extended(to: close.range)))
        self.setRecovery()
      }

      // The parser already applied the precedence of the parentheses. The
      // node keeps the range of the parentheses in the tree.
      expression = HCLSyntax.ParenthesizedExpression(
        expression: expression, range: open.range.extended(to: close.range))
      return HCLResult(expression, diagnostics: diagnostics)
    }
  }

  private func parseNumber() -> HCLResult<any Expression> {
    let token = read()
    return numberLitValue(token).map {
      HCLSyntax.LiteralValueExpression(value: $0, range: token.range)
    }
  }

  /// Parses a keyword, a variable or a function call.
  private func parseNameOrCall() -> Parsed<any Expression> {
    let token = read()
    if peek().type == .openParen || peek().type == .doubleColon {
      return finishParsingFunctionCall(token)
    }
    func literal(_ value: CtyValue) -> any Expression {
      HCLSyntax.LiteralValueExpression(value: value, range: token.range)
    }
    let expression: any Expression =
      switch token.text {
      case "true": literal(.true)
      case "false": literal(.false)
      case "null": literal(.null(.dynamic))
      default:
        HCLSyntax.ScopeTraversalExpression(
          traversal: HCLTraversal(token.text, range: token.range), range: token.range)
      }
    return .value(HCLResult(expression))
  }

  private func parseTemplateExpression() -> Parsed<any Expression> {
    let open = read()
    return parseTemplateContent(
      open.type == .openQuote ? .closeQuote : .closeHeredoc,
      flushHeredoc: HCLSyntax.tokenOpensFlushHeredoc(open)
    ).map { result in
      let range = open.range.extended(to: self.prevRange)
      return result.map { $0.content.expression(range: range) }
    }
  }

  private func parseUnaryOperation() -> Parsed<any Expression> {
    let symbol = read()
    // This parses a term, not a whole expression, so that a binary
    // operation after the operand stays out of it: -46+5 is (-46)+5, not
    // -(46+5).
    return parseExpressionWithTraversals().map { result in
      result.map { operand in
        HCLSyntax.UnaryOperationExpression(
          operator: symbol.type == .minus ? .negate : .logicalNot, operand: operand,
          range: symbol.range.extended(to: operand.range), symbolRange: symbol.range)
      }
    }
  }

  /// The result if no expression starts at the next token. A placeholder
  /// keeps the tree sound in spite of the parse errors.
  private func missingExpression() -> HCLResult<any Expression> {
    let next = peek()
    var diagnostics = HCLDiagnostics()
    if !recovery {
      diagnostics.append(
        next.type == .endOfFile
          ? .error(
            "Missing expression",
            detail: "Expected the start of an expression, but found the end of the file.",
            subject: next.range)
          : .error(
            "Invalid expression",
            detail: "Expected the start of an expression, but found an invalid expression token.",
            subject: next.range))
    }
    setRecovery()
    return HCLResult(
      HCLSyntax.LiteralValueExpression(value: .dynamic, range: next.range),
      diagnostics: diagnostics)
  }

  func parseTupleConstructor() -> Parsed<any Expression> {
    .later {
      let open = self.read()
      precondition(
        open.type == .openBracket, "the next token is not an open bracket")

      self.pushIncludeNewlines(false)

      if self.peek().keyword == .for {
        return self.finishParsingForExpression(open: open).map { result in
          self.popIncludeNewlines()
          return result
        }
      }

      // The range stays unknown if no closing bracket turns up.
      var closeRange = HCLRange.unknown
      var diagnostics = HCLDiagnostics()
      var expressions: [any Expression] = []

      return Trampoline.loop {
        if self.peek().type == .closeBracket {
          closeRange = self.read().range  // eat closer
          return .value(false)
        }

        return self.parseExpression().map { result in
          let (expression, expressionDiagnostics) = result.pair
          expressions.append(expression)
          diagnostics.append(contentsOf: expressionDiagnostics)

          if self.recovery && expressionDiagnostics.hasErrors {
            // A parse error likely left the peeker in a strange place, so
            // stop and try to go on after the closing bracket.
            closeRange = self.recover(.closeBracket).range
            return false
          }

          let next = self.peek()
          if next.type == .closeBracket {
            closeRange = self.read().range  // eat closer
            return false
          }

          if next.type != .comma {
            if !self.recovery {
              switch next.type {
              case .endOfFile:
                diagnostics.append(
                  .error(
                    "Unterminated tuple constructor expression",
                    detail:
                      "There is no corresponding closing bracket before the end of the file. This may be caused by incorrect bracket nesting elsewhere in this file.",
                    subject: open.range))
              default:
                diagnostics.append(
                  .error(
                    "Missing item separator",
                    detail: "Expected a comma to mark the beginning of the next item.",
                    subject: next.range,
                    context: open.range.extended(to: next.range)))
              }
            }
            closeRange = self.recover(.closeBracket).range
            return false
          }

          self.read()  // eat comma
          return true
        }
      }.map { _ in
        self.popIncludeNewlines()
        let tuple = HCLSyntax.TupleConstructorExpression(
          expressions: expressions, range: open.range.extended(to: closeRange),
          openRange: open.range)
        return HCLResult(tuple, diagnostics: diagnostics)
      }
    }
  }

  /// The value of a number literal token, or an unknown number and an
  /// error.
  func numberLitValue(_ token: Token) -> HCLResult<CtyValue> {
    // The parse is the same as a conversion of a string to a number, so
    // decimal numbers always mean the same thing.
    do {
      return HCLResult(try CtyValue.number(parsing: token.text))
    } catch {
      return HCLResult(
        .unknown(.number),
        diagnostics: [
          .error(
            "Invalid number literal",
            detail: "Failed to recognize the value of this number literal.",
            subject: token.range)
        ])
    }
  }
}
