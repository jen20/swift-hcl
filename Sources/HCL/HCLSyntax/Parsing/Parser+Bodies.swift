import Cty

extension HCLSyntax.Parser {
  func parseBody(_ end: TokenType) -> Parsed<Body> {
    .later {
      var attributes = [String: HCLSyntax.Attribute]()
      var blocks = [HCLSyntax.Block]()
      var diagnostics = HCLDiagnostics()

      let startRange = self.prevRange
      var endRange = HCLRange.unknown

      return Trampoline.loop {
        let next = self.peek()
        if next.type == end {
          endRange = self.nextRange
          self.read()
          return .value(false)
        }

        switch next.type {
        case .newline:
          self.read()
          return .value(true)
        case .identifier:
          return self.parseBodyItem().map { result in
            let (item, itemDiagnostics) = result.pair
            diagnostics.append(contentsOf: itemDiagnostics)
            switch item {
            case .block(let block):
              blocks.append(block)
            case .attribute(let attribute):
              if let existing = attributes[attribute.name] {
                diagnostics.append(
                  .error(
                    "Attribute redefined",
                    detail:
                      "The argument \(quoteString(attribute.name)) was already set at \(existing.nameRange). Each argument may be set only once.",
                    subject: attribute.nameRange))
              } else {
                attributes[attribute.name] = attribute
              }
            case nil:
              // A syntax error stopped the item. It left an error in the
              // diagnostics, and recovered to a place where the next item
              // can start.
              break
            }
            return true
          }
        default:
          let bad = self.read()
          if !self.recovery {
            switch bad.type {
            case .openQuote:
              diagnostics.append(
                .error(
                  "Invalid argument name",
                  detail: "Argument names must not be quoted.",
                  subject: bad.range))
            case .endOfFile:
              if end == .closeBrace {
                // A closing brace ends a block.
                diagnostics.append(
                  .error(
                    "Unclosed configuration block",
                    detail:
                      "There is no closing brace for this block before the end of the file. This may be caused by incorrect brace nesting elsewhere in this file.",
                    subject: startRange))
              } else {
                // The top-level body ends at EOF, so it does not get here.
                diagnostics.append(
                  .error(
                    "Unclosed configuration body",
                    detail: "Found end of file before the end of this configuration body.",
                    subject: startRange))
              }
            default:
              diagnostics.append(
                .error(
                  "Argument or block definition required",
                  detail: "An argument or block definition is required here.",
                  subject: bad.range))
            }
          }
          // Somewhere inside the body, for better diagnostics.
          endRange = self.prevRange
          // Recover to the token after the end of this body.
          self.recover(end)
          return .value(false)
        }
      }.map { _ in
        let body = Body(
          attributes: attributes, blocks: blocks,
          range: startRange.extended(to: endRange),
          endRange: HCLRange(filename: endRange.filename, start: endRange.end, end: endRange.end))
        return HCLResult(body, diagnostics: diagnostics)
      }
    }
  }

  func parseBodyItem() -> Parsed<HCLSyntax.BodyItem?> {
    .later {
      let ident = self.read()
      guard ident.type == .identifier else {
        self.recoverAfterBodyItem()
        return .value(
          HCLResult(
            nil,
            diagnostics: [
              .error(
                "Argument or block definition required",
                detail: "An argument or block definition is required here.",
                subject: ident.range)
            ]))
      }

      switch self.peek().type {
      case .equal:
        return self.finishParsingBodyAttribute(ident, singleLine: false).map {
          $0.map { .attribute($0) }
        }
      case .openQuote, .openBrace, .identifier:
        return self.finishParsingBodyBlock(ident).map { $0.map { .block($0) } }
      default:
        self.recoverAfterBodyItem()
        return .value(
          HCLResult(
            nil,
            diagnostics: [
              .error(
                "Argument or block definition required",
                detail:
                  "An argument or block definition is required here. To set an argument, use the equals sign \"=\" to introduce the argument value.",
                subject: ident.range)
            ]))
      }
    }
  }

  /// The body of a nested block with one attribute on one line, such as
  /// `foo { bar = baz }`. The attribute must be followed by the end token
  /// with no newline between.
  func parseSingleAttrBody(_ end: TokenType) -> Parsed<Body?> {
    .later {
      let ident = self.read()
      guard ident.type == .identifier else {
        self.recoverAfterBodyItem()
        return .value(
          HCLResult(
            nil,
            diagnostics: [
              .error(
                "Argument or block definition required",
                detail: "An argument or block definition is required here.",
                subject: ident.range)
            ]))
      }

      let next = self.peek()
      switch next.type {
      case .equal:
        return self.finishParsingBodyAttribute(ident, singleLine: true).map { result in
          let (attribute, diagnostics) = result.pair
          let body = Body(
            attributes: [attribute.name: attribute],
            range: attribute.range,
            endRange: HCLRange(
              filename: attribute.range.filename, start: attribute.range.end,
              end: attribute.range.end))
          return HCLResult(body, diagnostics: diagnostics)
        }
      case .openQuote, .openBrace, .identifier:
        self.recoverAfterBodyItem()
        return .value(
          HCLResult(
            nil,
            diagnostics: [
              .error(
                "Argument definition required",
                detail:
                  "A single-line block definition can contain only a single argument. If you meant to define argument \(quoteString(ident.text)), use an equals sign to assign it a value. To define a nested block, place it on a line of its own within its parent block.",
                subject: ident.range.extended(to: next.range))
            ]))
      default:
        self.recoverAfterBodyItem()
        return .value(
          HCLResult(
            nil,
            diagnostics: [
              .error(
                "Argument or block definition required",
                detail:
                  "An argument or block definition is required here. To set an argument, use the equals sign \"=\" to introduce the argument value.",
                subject: ident.range)
            ]))
      }
    }
  }

  func finishParsingBodyAttribute(_ ident: Token, singleLine: Bool) -> Parsed<Attribute> {
    .later {
      let equals = self.read()
      precondition(equals.type == .equal, "the next token is not the equals sign of an attribute")

      return self.parseExpression().map { result in
        let (expression, expressionDiagnostics) = result.pair
        var diagnostics = expressionDiagnostics
        var endRange: HCLRange
        if self.recovery && diagnostics.hasErrors {
          // Recovery inside expressions is tricky, so the peeker is likely
          // in a strange place. Go back to the start of a body item, so that
          // parsing can go on.
          endRange = self.prevRange
          self.recoverAfterBodyItem()
        } else {
          endRange = self.prevRange
          if !singleLine {
            let end = self.peek()
            if end.type != .newline && end.type != .endOfFile {
              if !self.recovery {
                var summary = "Missing newline after argument"
                var detail = "An argument definition must end with a newline."
                if end.type == .comma {
                  summary = "Unexpected comma after argument"
                  detail =
                    "Argument definitions must be separated by newlines, not commas. " + detail
                }
                diagnostics.append(
                  .error(
                    summary,
                    detail: detail,
                    subject: end.range,
                    context: ident.range.extended(to: end.range)))
              }
              endRange = self.prevRange
              self.recoverAfterBodyItem()
            } else {
              endRange = self.prevRange
              self.read()  // eat newline
            }
          }
        }

        let attribute = Attribute(
          name: ident.text,
          expression: expression,
          range: ident.range.extended(to: endRange),
          nameRange: ident.range,
          equalsRange: equals.range)
        return HCLResult(attribute, diagnostics: diagnostics)
      }
    }
  }

  func finishParsingBodyBlock(_ ident: Token) -> Parsed<Block> {
    .later {
      let blockType = ident.text
      var diagnostics = HCLDiagnostics()
      var labels: [String] = []
      var labelRanges: [HCLRange] = []

      var openBrace: Token
      labelLoop: while true {
        let token = self.peek()
        switch token.type {
        case .openBrace:
          openBrace = self.read()
          break labelLoop

        case .openQuote:
          let ((label, labelRange), labelDiagnostics) = self.parseQuotedStringLiteral().pair
          diagnostics.append(contentsOf: labelDiagnostics)
          labels.append(label)
          labelRanges.append(labelRange)
        // parseQuotedStringLiteral recovers up to the closing quote if it
        // finds a problem, so the search for labels and the body goes on.

        case .identifier:
          let token = self.read()
          labels.append(token.text)
          labelRanges.append(token.range)

        default:
          switch token.type {
          case .equal:
            diagnostics.append(
              .error(
                "Invalid block definition",
                detail:
                  "The equals sign \"=\" indicates an argument definition, and must not be used when defining a block.",
                subject: token.range,
                context: ident.range.extended(to: token.range)))
          case .newline:
            diagnostics.append(
              .error(
                "Invalid block definition",
                detail:
                  "A block definition must have block content delimited by \"{\" and \"}\", starting on the same line as the block header.",
                subject: token.range,
                context: ident.range.extended(to: token.range)))
          default:
            if !self.recovery {
              diagnostics.append(
                .error(
                  "Invalid block definition",
                  detail:
                    "Either a quoted string block label or an opening brace (\"{\") is expected here.",
                  subject: token.range,
                  context: ident.range.extended(to: token.range)))
            }
          }

          self.recoverAfterBodyItem()

          // The last label range takes the place of the close brace range,
          // so that the range of the block covers its whole header.
          let block = Block(
            type: blockType,
            labels: labels,
            body: Body(range: ident.range, endRange: ident.range),
            typeRange: ident.range,
            labelRanges: labelRanges,
            openBraceRange: ident.range,
            closeBraceRange: labelRanges.last ?? ident.range)
          return .value(HCLResult(block, diagnostics: diagnostics))
        }
      }

      // The peeker is just after the opening brace, so the nested body
      // starts here.
      let parsedBody: Parsed<Body?>
      switch self.peek().type {
      case .newline, .endOfFile, .closeBrace:
        parsedBody = self.parseBody(.closeBrace).map { $0.map(Optional.some) }
      default:
        // Special one-line, single-attribute block parsing mode.
        parsedBody = self.parseSingleAttrBody(.closeBrace).map { result in
          let (body, bodyDiagnostics) = result.pair
          self.finishSingleAttrBody(ident, openBrace, &diagnostics)
          return HCLResult(body, diagnostics: bodyDiagnostics)
        }
      }

      return parsedBody.map { result in
        let (body, bodyDiagnostics) = result.pair
        diagnostics.append(contentsOf: bodyDiagnostics)
        let closeBraceRange = self.prevRange

        let endOfLine = self.peek()
        if endOfLine.type == .newline || endOfLine.type == .endOfFile {
          self.read()  // eat newline
        } else {
          if !self.recovery {
            diagnostics.append(
              .error(
                "Missing newline after block definition",
                detail: "A block definition must end with a newline.",
                subject: endOfLine.range,
                context: ident.range.extended(to: endOfLine.range)))
          }
          self.recoverAfterBodyItem()
        }

        // A block never has a nil body, since a caller may analyze a
        // partial result after an error, so a placeholder takes the place
        // of a body that a syntax error stopped.
        let block = Block(
          type: blockType,
          labels: labels,
          body: body
            ?? Body(
              range: openBrace.range.extended(to: closeBraceRange),
              endRange: closeBraceRange),
          typeRange: ident.range,
          labelRanges: labelRanges,
          openBraceRange: openBrace.range,
          closeBraceRange: closeBraceRange)
        return HCLResult(block, diagnostics: diagnostics)
      }
    }
  }

  /// The check of the closing brace of a single-line block.
  private func finishSingleAttrBody(
    _ ident: Token, _ openBrace: Token, _ diagnostics: inout HCLDiagnostics
  ) {
    switch peek().type {
    case .closeBrace:
      read()  // the happy path: just eat the closing brace
    case .comma:
      // The comma-separated style of object constructors is not allowed
      // for blocks.
      diagnostics.append(
        .error(
          "Invalid single-argument block definition",
          detail:
            "Single-line block syntax can include only one argument definition. To define multiple arguments, use the multi-line block syntax with one argument definition per line.",
          subject: peek().range))
      recover(.closeBrace)
    case .newline:
      // A mixture of single and multi-line syntax is not allowed.
      diagnostics.append(
        .error(
          "Invalid single-argument block definition",
          detail:
            "An argument definition on the same line as its containing block creates a single-line block definition, which must also be closed on the same line. Place the block's closing brace immediately after the argument definition.",
          subject: peek().range))
      recover(.closeBrace)
    default:
      // The intent is not clear, so leave it out in recovery mode.
      if !recovery {
        if peek().type == .endOfFile {
          diagnostics.append(
            .error(
              "Unclosed configuration block",
              detail:
                "There is no closing brace for this block before the end of the file. This may be caused by incorrect brace nesting elsewhere in this file.",
              subject: openBrace.range,
              context: ident.range.extended(to: openBrace.range)))
        } else {
          diagnostics.append(
            .error(
              "Invalid single-argument block definition",
              detail:
                "A single-line block definition must end with a closing brace immediately after its single argument definition.",
              subject: peek().range))
        }
      }
      recover(.closeBrace)
    }
  }

  /// Reads tokens up to the end of the current body item: a newline
  /// outside any bracket, or EOF.
  func recoverAfterBodyItem() {
    recovery = true
    var open: [TokenType] = []

    tokenLoop: while true {
      let token = read()

      switch token.type {
      case .newline:
        if open.isEmpty {
          break tokenLoop
        }

      case .endOfFile:
        break tokenLoop

      case .openBrace, .openBracket, .openParen, .openQuote, .openHeredoc, .templateInterpolation,
        .templateControl:
        open.append(token.type)

      case .closeBrace, .closeBracket, .closeParen, .closeQuote, .closeHeredoc:
        let opener = matchingBracket(for: token.type)
        while let last = open.last, last != opener {
          open.removeLast()
        }
        if !open.isEmpty {
          open.removeLast()
        }

      case .templateSequenceEnd:
        while let last = open.last, last != .templateInterpolation, last != .templateControl {
          open.removeLast()
        }
        if !open.isEmpty {
          open.removeLast()
        }

      default:
        break
      }
    }
  }
}
