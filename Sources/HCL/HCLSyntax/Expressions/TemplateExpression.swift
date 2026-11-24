import Cty

extension HCLSyntax {
  /// A template: string literals and interpolated expressions, whose
  /// values are joined into a string.
  public final class TemplateExpression: Expression, EvaluatingExpression {
    /// The parts of the template, in order.
    public var parts: [any Expression] { partsSlot.value }

    private let partsSlot: ReleaseSlot<[any Expression]>

    /// The range of the whole template.
    public let range: HCLRange

    /// Creates a template expression.
    public init(parts: [any Expression], range: HCLRange = .unknown) {
      self.partsSlot = ReleaseSlot(parts)
      self.range = range
    }

    func evaluate(_ context: HCLEvaluationContext?) -> Trampoline<Evaluation> {
      .later {
        var buffer = ""
        var diagnostics = HCLDiagnostics()
        var isKnown = true

        // The marks of the values in the template.
        var marks = CtyValueMarks()

        return Trampoline.forEach(self.parts) { part in
          return HCLSyntax.evaluate(part, context).map { result in
            let (partValue, partDiagnostics) = result.pair
            diagnostics.append(contentsOf: partDiagnostics)

            if partValue.isNull {
              diagnostics.append(
                .error(
                  "Invalid template interpolation value",
                  detail:
                    "The expression result is null. Cannot include a null value in a string template.",
                  subject: part.range, context: self.range, expression: part,
                  evaluationContext: context))
              return
            }

            let (unmarkedValue, partMarks) = partValue.unmarked()
            marks.formUnion(partMarks)

            if !partValue.isKnown {
              // An unknown part makes the whole result unknown. The other
              // parts are still evaluated for their diagnostics.
              isKnown = false
              return
            }

            let stringValue: CtyValue
            do {
              stringValue = try unmarkedValue.converted(to: .string)
            } catch {
              diagnostics.append(
                .error(
                  "Invalid template interpolation value",
                  detail: "Cannot include the given value in a string template: \(error).",
                  subject: part.range, context: self.range, expression: part,
                  evaluationContext: context))
              return
            }

            // After an unknown part, the parts are only validated, so the
            // buffer holds only the known prefix of the result.
            if isKnown && !diagnostics.hasErrors {
              buffer += stringValue.stringValue
            }
          }
        }.map { _ in
          var result: CtyValue
          if !isKnown {
            result = .unknown(.string)
            // An invalid input makes the partial result suspect.
            if !diagnostics.hasErrors && !buffer.isEmpty {
              // A limit on the length of the prefix: 128 bytes is about
              // 10% of the safety limits in the msgpack decoder of cty.
              // stringPrefix removes incomplete grapheme clusters at the
              // end.
              result = result.refined { $0.requirePrefix(utf8Prefix(buffer, 128)) }
            }
          } else {
            result = .string(buffer)
          }

          // A template result is never null.
          result = result.refinedAsNotNull()

          return HCLResult(result.withMarks(marks), diagnostics: diagnostics)
        }
      }
    }

    /// The start range of the first part.
    public var startRange: HCLRange {
      HCLSyntax.startRange(of: self)
    }

    /// Whether the template is only one string literal, as a simple quoted
    /// string such as `"foo"` makes. Then the value of the template with
    /// no context is that literal.
    ///
    /// Templates such as `"${"foo"}"` and `"${1}"` are not string literals
    /// here, because the method finds where the user meant a literal
    /// string, not where a literal is the result of how templates unwrap.
    public var isStringLiteral: Bool {
      parts.count == 1 && parts[0] is LiteralValueExpression
    }

    /// The child nodes, in order.
    public var children: [any Node] { parts }
  }

  /// Joins the values of a tuple that a template construct makes, such as
  /// a `for` directive, into one string. The template parser makes it as
  /// part of the tree of a `for` directive.
  public final class TemplateJoinExpression: Expression, EvaluatingExpression {
    /// The expression that gives the tuple.
    public var tuple: any Expression { tupleSlot.value }

    private let tupleSlot: ReleaseSlot<any Expression>

    /// An expression that joins the values of the tuple.
    public init(tuple: any Expression) {
      self.tupleSlot = ReleaseSlot(tuple)
    }

    func evaluate(_ context: HCLEvaluationContext?) -> Trampoline<Evaluation> {
      HCLSyntax.evaluate(tuple, context).map { result in
        let (tuple, diagnostics) = result.pair
        return self.join(tuple, diagnostics, context)
      }
    }

    private func join(
      _ tuple: CtyValue, _ diagnostics: HCLDiagnostics, _ context: HCLEvaluationContext?
    ) -> Evaluation {
      var diagnostics = diagnostics
      // A null or a value that is not a tuple is a bug in the code that
      // made the tree.
      precondition(!tuple.isNull, "the parts of a template join are null")
      if tuple.type == .dynamic {
        return HCLResult(.unknown(.string), diagnostics: diagnostics)
      }
      precondition(tuple.type.isTupleType, "the parts of a template join are not a tuple")
      if !tuple.isKnown {
        return HCLResult(.unknown(.string), diagnostics: diagnostics)
      }

      let (unmarkedTuple, marks) = tuple.unmarked()
      var allMarks = [marks]
      var buffer = ""
      for (_, value) in unmarkedTuple.elements {
        if value.isNull {
          diagnostics.append(
            .error(
              "Invalid template interpolation value",
              detail:
                "An iteration result is null. Cannot include a null value in a string template.",
              subject: range, expression: self, evaluationContext: context))
          continue
        }
        if value.type == .dynamic {
          return HCLResult(CtyValue.unknown(.string).withMarks(marks), diagnostics: diagnostics)
        }
        let stringValue: CtyValue
        do {
          stringValue = try value.converted(to: .string)
        } catch {
          diagnostics.append(
            .error(
              "Invalid template interpolation value",
              detail:
                "Cannot include one of the interpolation results into the string template: \(error).",
              subject: range, expression: self, evaluationContext: context))
          continue
        }
        if !value.isKnown {
          return HCLResult(CtyValue.unknown(.string).withMarks(marks), diagnostics: diagnostics)
        }

        let (unmarkedString, stringMarks) = stringValue.unmarked()
        if !stringMarks.isEmpty {
          allMarks.append(stringMarks)
        }
        buffer += unmarkedString.stringValue
      }

      var result = CtyValue.string(buffer)
      for marks in allMarks {
        result = result.withMarks(marks)
      }
      return HCLResult(result, diagnostics: diagnostics)
    }

    /// The range of the tuple expression.
    public var range: HCLRange { tuple.range }

    /// The start range of the tuple expression.
    public var startRange: HCLRange {
      HCLSyntax.startRange(of: self)
    }

    /// The child nodes, in order.
    public var children: [any Node] { [tuple] }
  }

  /// A template that is only one interpolation sequence, in place of a
  /// ``TemplateExpression``. Its value is the value of the interpolated
  /// expression, with no conversion to a string.
  public final class InterpolationExpression: Expression, EvaluatingExpression {
    /// The interpolated expression.
    public var wrapped: any Expression { wrappedSlot.value }

    private let wrappedSlot: ReleaseSlot<any Expression>

    /// The range of the whole template.
    public let range: HCLRange

    /// A template from its interpolated expression and its range.
    public init(wrapped: any Expression, range: HCLRange = .unknown) {
      self.wrappedSlot = ReleaseSlot(wrapped)
      self.range = range
    }

    func evaluate(_ context: HCLEvaluationContext?) -> Trampoline<Evaluation> {
      HCLSyntax.evaluate(wrapped, context)
    }

    /// The range of the whole template.
    public var startRange: HCLRange { range }

    /// The child nodes, in order.
    public var children: [any Node] { [wrapped] }
  }
}

/// The longest prefix of the string with at most `limit` UTF-8 bytes. If
/// the limit falls inside a character, the cut is at the start of that
/// character, which the refinement drops anyway as part of an
/// incomplete grapheme cluster at the end.
private func utf8Prefix(_ string: String, _ limit: Int) -> String {
  var end =
    string.utf8.index(string.utf8.startIndex, offsetBy: limit, limitedBy: string.utf8.endIndex)
    ?? string.utf8.endIndex
  while end != string.utf8.endIndex && end.samePosition(in: string.unicodeScalars) == nil {
    end = string.utf8.index(before: end)
  }
  return String(string.utf8[..<end])!
}
