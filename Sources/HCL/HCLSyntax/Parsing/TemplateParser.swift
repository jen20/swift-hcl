// The template parser is recursive: an interpolation holds an
// expression, which can hold a template, and a directive holds the
// directives inside it. Each such function returns a Trampoline, as in
// Parser.swift.

import Cty

extension HCLSyntax.Parser {
  func parseTemplate() -> Parsed<any Expression> {
    parseTemplate(.endOfFile, flushHeredoc: false)
  }

  func parseTemplate(_ end: TokenType, flushHeredoc: Bool) -> Parsed<any Expression> {
    parseTemplateContent(end, flushHeredoc: flushHeredoc).map { result in
      result.map { $0.content.expression(range: $0.range) }
    }
  }

  /// What is in a template.
  enum TemplateContent {
    /// Only one interpolation, whose value is the value of the template.
    case interpolation(any Expression)
    /// Literals, interpolations and directives, whose values join into a
    /// string.
    case parts([any Expression])

    /// The expression for the template, which has the given range.
    func expression(range: HCLRange) -> any Expression {
      switch self {
      case .interpolation(let expression):
        HCLSyntax.InterpolationExpression(wrapped: expression, range: range)
      case .parts(let expressions):
        HCLSyntax.TemplateExpression(parts: expressions, range: range)
      }
    }
  }

  /// The content of a template up to the end token, with its range.
  func parseTemplateContent(
    _ end: TokenType, flushHeredoc: Bool
  ) -> Parsed<(content: TemplateContent, range: HCLRange)> {
    parseTemplateParts(end).then { result in
      var parts = result.value
      if flushHeredoc {
        parts.removeCommonIndentation()
      }
      parts.mergeAdjacentLiterals()
      let range = parts.range
      let isInterpolation =
        // One real token and the synthetic end token.
        if parts.tokens.count == 2, case .interpolation = parts.tokens[0] { true } else { false }
      return TemplateParser(parts.tokens).parseRoot().map { root in
        let content: TemplateContent =
          isInterpolation ? .interpolation(root.value[0]) : .parts(root.value)
        return HCLResult(
          (content, range), diagnostics: result.diagnostics + root.diagnostics)
      }
    }
  }
}

/// The parser that makes a syntax tree from template tokens.
///
/// It is a class because the deferred steps of its trampolines capture it.
final class TemplateParser {
  typealias Expression = HCLSyntax.Expression

  let tokens: [TemplateToken]
  var position = 0

  /// The diagnostics so far, in the order in which they arise. One list for
  /// the whole parse keeps that order without a copy at each level of nested
  /// directives.
  var diagnostics = HCLDiagnostics()

  init(_ tokens: [TemplateToken]) {
    self.tokens = tokens
  }

  func peek() -> TemplateToken {
    tokens[position]
  }

  @discardableResult
  func read() -> TemplateToken {
    let token = peek()
    if case .end = token {
    } else {
      position += 1
    }
    return token
  }

  func parseRoot() -> Trampoline<HCLResult<[any Expression]>> {
    .later {
      var expressions: [any Expression] = []
      return Trampoline.loop {
        if case .end = self.peek() {
          return .value(false)
        }
        return self.parseExpression().map { expression in
          expressions.append(expression)
          return true
        }
      }.map { _ in HCLResult(expressions, diagnostics: self.diagnostics) }
    }
  }

  func parseExpression() -> Trampoline<any Expression> {
    .later {
      switch self.peek() {
      case .literal(let value, let range):
        self.read()  // eat literal
        return .value(HCLSyntax.LiteralValueExpression(value: .string(value), range: range))

      case .interpolation(let expression, _):
        self.read()  // eat interpolation
        return .value(expression)

      case .if:
        return self.parseIf()

      case .for:
        return self.parseFor()

      case .end(let range):
        self.read()  // eat erroneous token
        // A caller should give a more helpful diagnostic for its context
        // before this one.
        self.diagnostics.append(
          .error(
            "Unexpected end of template",
            detail: "The control directives within this template are unbalanced.",
            subject: range))
        return .value(placeholder(range))

      case .endControl(let type, let range):
        self.read()  // eat erroneous token
        self.diagnostics.append(
          .error(
            "Unexpected \(type.name) directive",
            detail: "The control directives within this template are unbalanced.",
            subject: range))
        return .value(placeholder(range))
      }
    }
  }

  /// Parses the expressions up to an end directive or the end of the
  /// template. `onEnd` handles the end directive, which the parser has
  /// read, and gives whether to go on.
  private func parseUntilDirective(
    into expressions: @escaping (any Expression) -> Void,
    onEnd: @escaping (_ token: TemplateToken) -> Bool
  ) -> Trampoline<Void> {
    Trampoline.loop {
      switch self.peek() {
      case .end:
        return .value(onEnd(self.peek()))
      case .endControl:
        return .value(onEnd(self.read()))
      default:
        return self.parseExpression().map { expression in
          expressions(expression)
          return true
        }
      }
    }
  }

  func parseIf() -> Trampoline<any Expression> {
    .later {
      guard case .if(let condition, let openRange) = self.read() else {
        preconditionFailure("the next token is not the start of an if directive")
      }

      var ifExpressions: [any Expression] = []
      var elseExpressions: [any Expression] = []
      var inElse = false
      var endifRange = HCLRange.unknown
      var failure: (any Expression)?

      return self.parseUntilDirective(
        into: { expression in
          if inElse {
            elseExpressions.append(expression)
          } else {
            ifExpressions.append(expression)
          }
        },
        onEnd: { token in
          switch token {
          case .end(let range):
            self.diagnostics.append(
              .error(
                "Unexpected end of template",
                detail:
                  "The if directive at \(openRange) is missing its corresponding endif directive.",
                subject: range))
            failure = placeholder(range)
            return false
          case .endControl(.else, let range):
            if !inElse {
              inElse = true
              return true
            }
            self.diagnostics.append(
              .error(
                "Unexpected else directive",
                detail: "Already in the else clause for the if started at \(openRange).",
                subject: range))
            failure = placeholder(range)
            return false
          case .endControl(.endIf, let range):
            endifRange = range
            return false
          case .endControl(let type, let range):
            self.diagnostics.append(
              .error(
                "Unexpected \(type.name) directive",
                detail: "Expecting an endif directive for the if started at \(openRange).",
                subject: range))
            failure = placeholder(range)
            return false
          default:
            preconditionFailure("not an end directive")
          }
        }
      ).map { _ in
        if let failure {
          return failure
        }

        if ifExpressions.isEmpty {
          ifExpressions.append(
            HCLSyntax.LiteralValueExpression(
              value: .string(""),
              range: HCLRange(
                filename: openRange.filename, start: openRange.end, end: openRange.end)))
        }
        if elseExpressions.isEmpty {
          elseExpressions.append(
            HCLSyntax.LiteralValueExpression(
              value: .string(""),
              range: HCLRange(
                filename: endifRange.filename, start: endifRange.start, end: endifRange.start)))
        }

        let trueExpression = HCLSyntax.TemplateExpression(
          parts: ifExpressions,
          range: ifExpressions[0].range.extended(to: ifExpressions[ifExpressions.count - 1].range))
        let falseExpression = HCLSyntax.TemplateExpression(
          parts: elseExpressions,
          range: elseExpressions[0].range.extended(
            to: elseExpressions[elseExpressions.count - 1].range))

        let conditional = HCLSyntax.ConditionalExpression(
          condition: condition, trueResult: trueExpression, falseResult: falseExpression,
          range: openRange.extended(to: endifRange))
        return conditional
      }
    }
  }

  func parseFor() -> Trampoline<any Expression> {
    .later {
      guard
        case .for(let keyVariable, let valueVariable, let collection, let openRange) = self.read()
      else {
        preconditionFailure("the next token is not the start of a for directive")
      }

      var contentExpressions: [any Expression] = []
      var endforRange = HCLRange.unknown
      var failure: (any Expression)?

      return self.parseUntilDirective(
        into: { contentExpressions.append($0) },
        onEnd: { token in
          switch token {
          case .end(let range):
            self.diagnostics.append(
              .error(
                "Unexpected end of template",
                detail:
                  "The for directive at \(openRange) is missing its corresponding endfor directive.",
                subject: range))
            failure = placeholder(range)
          case .endControl(.else, let range):
            self.diagnostics.append(
              .error(
                "Unexpected else directive",
                detail: "An else clause is not expected for a for directive.",
                subject: range))
            failure = placeholder(range)
          case .endControl(.endFor, let range):
            endforRange = range
          case .endControl(let type, let range):
            self.diagnostics.append(
              .error(
                "Unexpected \(type.name) directive",
                detail:
                  "Expecting an endfor directive corresponding to the for directive at \(openRange).",
                subject: range))
            failure = placeholder(range)
          default:
            preconditionFailure("not an end directive")
          }
          return false
        }
      ).map { _ in
        if let failure {
          return failure
        }

        if contentExpressions.isEmpty {
          contentExpressions.append(
            HCLSyntax.LiteralValueExpression(
              value: .string(""),
              range: HCLRange(
                filename: openRange.filename, start: openRange.end, end: openRange.end)))
        }

        let content = HCLSyntax.TemplateExpression(
          parts: contentExpressions,
          range: contentExpressions[0].range.extended(
            to: contentExpressions[contentExpressions.count - 1].range))

        let forExpression = HCLSyntax.ForExpression(
          keyVariable: keyVariable, valueVariable: valueVariable,
          collectionExpression: collection, keyExpression: nil, valueExpression: content,
          conditionExpression: nil, range: openRange.extended(to: endforRange),
          openRange: openRange, closeRange: endforRange)

        return HCLSyntax.TemplateJoinExpression(tuple: forExpression)
      }
    }
  }
}

private func placeholder(_ range: HCLRange) -> any HCLSyntax.Expression {
  HCLSyntax.LiteralValueExpression(value: .dynamic, range: range)
}
