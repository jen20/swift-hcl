import Cty

extension HCLSyntax {
  /// An expression that gives the value of one of two expressions, as a
  /// condition decides: `condition ? true_result : false_result`.
  public final class ConditionalExpression: Expression, EvaluatingExpression {
    /// The condition. Its value must be a bool.
    public var condition: any Expression { conditionSlot.value }

    private let conditionSlot: ReleaseSlot<any Expression>

    /// The expression that gives the result if the condition is true.
    public var trueResult: any Expression { trueResultSlot.value }

    private let trueResultSlot: ReleaseSlot<any Expression>

    /// The expression that gives the result if the condition is false.
    public var falseResult: any Expression { falseResultSlot.value }

    private let falseResultSlot: ReleaseSlot<any Expression>

    /// The range from the start of the condition to the end of the false
    /// result.
    public let range: HCLRange

    /// Creates a conditional expression.
    public init(
      condition: any Expression, trueResult: any Expression, falseResult: any Expression,
      range: HCLRange = .unknown
    ) {
      self.conditionSlot = ReleaseSlot(condition)
      self.trueResultSlot = ReleaseSlot(trueResult)
      self.falseResultSlot = ReleaseSlot(falseResult)
      self.range = range
    }

    func evaluate(_ context: HCLEvaluationContext?) -> Trampoline<Evaluation> {
      HCLSyntax.evaluate(trueResult, context).then { trueEvaluation in
        HCLSyntax.evaluate(self.falseResult, context).then { falseEvaluation in
          self.chooseResult(trueEvaluation, falseEvaluation, context)
        }
      }
    }

    private func chooseResult(
      _ trueEvaluation: Evaluation, _ falseEvaluation: Evaluation, _ context: HCLEvaluationContext?
    ) -> Trampoline<Evaluation> {
      let trueValue = trueEvaluation.value
      let falseValue = falseEvaluation.value

      var resultType: CtyType? = .dynamic
      var conversions: [CtyConversion?] = [nil, nil]
      let dynamicNull = CtyValue.null(.dynamic)

      if trueValue == dynamicNull {
        // A null literal converts to the type of the other result, so the
        // result type need not fall back to the dynamic type.
        resultType = falseValue.type
        conversions[0] = CtyConversion(
          from: .dynamic, to: falseValue.type, allowing: .valueDependent)
      } else if falseValue == dynamicNull {
        resultType = trueValue.type
        conversions[1] = CtyConversion(
          from: .dynamic, to: trueValue.type, allowing: .valueDependent)
      } else if trueValue.type == .dynamic || falseValue.type == .dynamic {
        // A value of the dynamic type passes through any
        // conversion, so the result type stays unknown and no conversion
        // is needed.
      } else if let unified = CtyType.unified(
        [trueValue.type, falseValue.type], allowing: .valueDependent)
      {
        resultType = unified.type
        conversions = unified.conversions
      } else {
        resultType = nil
      }

      guard let resultType else {
        return .value(
          HCLResult(
            .dynamic,
            diagnostics: [
              .error(
                "Inconsistent conditional result types",
                detail:
                  "The true and false result expressions must have consistent types. \(describeConditionalTypeMismatch(trueValue.type, falseValue.type)).",
                subject: trueResult.range.extended(to: falseResult.range), context: range,
                expression: self, evaluationContext: context)
            ]))
      }

      return HCLSyntax.evaluate(condition, context).map { result in
        let (conditionValue, conditionDiagnostics) = result.pair
        return self.finish(
          conditionValue, conditionDiagnostics, trueEvaluation, falseEvaluation, resultType,
          conversions, context)
      }
    }

    private func finish(
      _ conditionValue: CtyValue, _ conditionDiagnostics: HCLDiagnostics,
      _ trueEvaluation: Evaluation, _ falseEvaluation: Evaluation, _ resultType: CtyType,
      _ conversions: [CtyConversion?], _ context: HCLEvaluationContext?
    ) -> Evaluation {
      var diagnostics = conditionDiagnostics
      if conditionValue.isNull {
        diagnostics.append(
          .error(
            "Null condition",
            detail: "The condition value is null. Conditions must either be true or false.",
            subject: condition.range, context: range, expression: condition,
            evaluationContext: context))
        return HCLResult(.unknown(resultType), diagnostics: diagnostics)
      }

      // The result has the marks of all three values. The condition can be
      // unknown, and a caller must handle the marks of either result
      // anyway, so this gives consistent results.
      let (condition, conditionMarks) = conditionValue.unmarked()
      let (trueValue, trueMarks) = trueEvaluation.value.unmarked()
      let (falseValue, falseMarks) = falseEvaluation.value.unmarked()

      if !condition.isKnown {
        let value = unknownResult(trueValue, falseValue, resultType)
        return HCLResult(
          value.withMarks(conditionMarks, trueMarks, falseMarks), diagnostics: diagnostics)
      }

      let boolCondition: CtyValue
      do {
        boolCondition = try condition.converted(to: .bool)
      } catch {
        diagnostics.append(
          .error(
            "Incorrect condition type",
            detail: "The condition expression must be of type bool.",
            subject: self.condition.range, context: range, expression: self.condition,
            evaluationContext: context))
        return HCLResult(.unknown(resultType), diagnostics: diagnostics)
      }

      let chooseTrue = isTrue(boolCondition)
      var result = chooseTrue ? trueValue : falseValue
      diagnostics.append(
        contentsOf: chooseTrue ? trueEvaluation.diagnostics : falseEvaluation.diagnostics)
      if let conversion = conversions[chooseTrue ? 0 : 1] {
        do {
          result = try conversion(result)
        } catch {
          // The unsafe conversion failed with the actual result value.
          let expression = chooseTrue ? trueResult : falseResult
          diagnostics.append(
            .error(
              "Inconsistent conditional result types",
              detail:
                "The \(chooseTrue ? "true" : "false") result value has the wrong type: \(error).",
              subject: expression.range, context: range, expression: expression,
              evaluationContext: context))
          result = .unknown(resultType)
        }
      }
      return HCLResult(
        result.withMarks(conditionMarks, trueMarks, falseMarks), diagnostics: diagnostics)
    }

    /// The result for an unknown condition, with no marks: refined from
    /// what both results have in common.
    private func unknownResult(
      _ trueValue: CtyValue, _ falseValue: CtyValue, _ resultType: CtyType
    ) -> CtyValue {
      let trueRange = trueValue.range
      let falseRange = falseValue.range

      if trueValue.isNull && falseValue.isNull {
        return .null(resultType)
      }
      let canBeNull = trueRange.canBeNull || falseRange.canBeNull

      // Two numbers can give a range for the result.
      if trueValue.type == .number && falseValue.type == .number {
        return CtyValue.unknown(.number).refined {
          if !canBeNull { $0.excludeNull() }
          $0.limitNumber(
            from: looserBound(trueRange.lowerBound, falseRange.lowerBound) { $0.isLess(than: $1) },
            to: looserBound(trueRange.upperBound, falseRange.upperBound) { $0.isGreater(than: $1) })
        }
      }

      // Two collections of the same type can give a range of lengths.
      if trueValue.type.isCollectionType && trueValue.type == falseValue.type {
        return CtyValue.unknown(resultType).refined {
          if !canBeNull { $0.excludeNull() }
          $0.limitLength(to: min(trueRange.minimumLength, falseRange.minimumLength)...)
          if let trueMaximum = trueRange.maximumLength,
            let falseMaximum = falseRange.maximumLength
          {
            $0.limitLength(to: ...max(trueMaximum, falseMaximum))
          }
        }
      }

      let result = CtyValue.unknown(resultType)
      return canBeNull ? result : result.refinedAsNotNull()
    }

    /// The bound that allows more numbers. `isLooser` compares the numbers
    /// of two bounds.
    private func looserBound(
      _ a: CtyValueRange.Bound, _ b: CtyValueRange.Bound,
      isLooser: (CtyValue, CtyValue) -> CtyValue
    ) -> CtyValueRange.Bound {
      guard let aValue = a.value, let bValue = b.value else { return .unbounded }
      if isTrue(aValue.isEqual(to: bValue)) {
        if case .inclusive = a { return a }
        return b
      }
      return isTrue(isLooser(aValue, bValue)) ? a : b
    }

    /// The start range of the condition.
    public var startRange: HCLRange {
      HCLSyntax.startRange(of: condition)
    }

    /// The child nodes, in order.
    public var children: [any Node] { [condition, trueResult, falseResult] }
  }
}

/// A description of the difference between the types of the two results
/// of a conditional expression, for a user who wants to know why the
/// expression is not valid.
///
/// Only call it with two different types that do not unify. A loop goes
/// down into the types that differ and builds a prefix of the message.
private func describeConditionalTypeMismatch(_ trueType: CtyType, _ falseType: CtyType) -> String {
  var prefix = ""
  var trueType = trueType
  var falseType = falseType

  descend: while true {
    // The hard cases are two types of the same structural kind, as the
    // friendly name of each is only "object" or "tuple".
    switch (trueType.kind, falseType.kind) {
    case (.object(let trueObject), .object(let falseObject)):
      // The names are in order, so that the message is the same each time
      // when several attributes differ.
      for (name, trueAttribute) in trueObject.sortedAttributes {
        guard let falseAttribute = falseObject[name] else {
          return prefix
            + "The 'true' value includes object attribute \(quoteString(name)), which is absent in the 'false' value"
        }
        if trueAttribute != falseAttribute {
          prefix += "Type mismatch for object attribute \(quoteString(name)): "
          trueType = trueAttribute
          falseType = falseAttribute
          continue descend
        }
      }
      for name in falseObject.attributeNames where trueObject[name] == nil {
        return prefix
          + "The 'false' value includes object attribute \(quoteString(name)), which is absent in the 'true' value"
      }

    case (.tuple(let trueElements), .tuple(let falseElements)):
      if trueElements.count != falseElements.count {
        return prefix
          + "The 'true' tuple has length \(trueElements.count), but the 'false' tuple has length \(falseElements.count)"
      }
      for index in trueElements.indices where trueElements[index] != falseElements[index] {
        prefix += "Type mismatch for tuple element \(index): "
        trueType = trueElements[index]
        falseType = falseElements[index]
        continue descend
      }

    case (.list(let trueElement), .list(let falseElement)),
      (.set(let trueElement), .set(let falseElement)),
      (.map(let trueElement), .map(let falseElement)):
      // Only go into elements that are both objects or both tuples. That
      // avoids a useless message such as "The 'true' value is list of
      // object, but the 'false' value is list of object".
      switch (trueElement.kind, falseElement.kind) {
      case (.object, .object), (.tuple, .tuple):
        let noun =
          if trueType.isListType { "list" } else if trueType.isSetType { "set" } else { "map" }
        prefix += "Mismatched \(noun) element types: "
        trueType = trueElement
        falseType = falseElement
        continue descend
      default: break
      }

    default: break
    }

    // With no more special message, name the two types.
    let trueName = trueType.friendlyName
    let falseName = falseType.friendlyName
    if trueName == falseName {
      // The last resort, when no rule above applies but the types have
      // the same friendly name, such as lists of lists of different tuple
      // types.
      return prefix
        + "At least one deeply-nested attribute or element is not compatible across both the 'true' and the 'false' value"
    }
    return prefix + "The 'true' value is \(trueName), but the 'false' value is \(falseName)"
  }
}
