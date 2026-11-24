import Cty

extension HCLSyntax {
  /// A `for` expression, which makes a tuple or an object from the elements
  /// of a collection:
  ///
  ///     tuple = [for i, v in list: upper(v) if i > 2]
  ///     object = {for k, v in map: k => upper(v)}
  ///     object_of_tuples = {for v in list: v.key: v...}
  public final class ForExpression: Expression, EvaluatingExpression {
    /// The name of the key variable, or `nil` if the expression does not
    /// name the key.
    public let keyVariable: String?

    /// The name of the value variable.
    public let valueVariable: String

    /// The expression of the collection that the expression iterates over.
    public var collectionExpression: any Expression { collectionExpressionSlot.value }

    private let collectionExpressionSlot: ReleaseSlot<any Expression>

    /// The expression of each key of an object, or `nil` for a tuple.
    public var keyExpression: (any Expression)? { keyExpressionSlot.value }

    private let keyExpressionSlot: ReleaseSlot<(any Expression)?>

    /// The expression of each element of a tuple, or of each value of an
    /// object.
    public var valueExpression: any Expression { valueExpressionSlot.value }

    private let valueExpressionSlot: ReleaseSlot<any Expression>

    /// The expression of the `if` clause, or `nil` if there is none.
    public var conditionExpression: (any Expression)? { conditionExpressionSlot.value }

    private let conditionExpressionSlot: ReleaseSlot<(any Expression)?>

    /// Whether the values of each key go into a tuple, with the ellipsis
    /// (`...`) after the value expression of an object.
    public let groupsValuesByKey: Bool

    /// The range from the opening bracket or brace to the closing one.
    public let range: HCLRange

    /// The range of the opening bracket or brace. In a template, the range of
    /// the `for` directive.
    public let openRange: HCLRange

    /// The range of the closing bracket or brace. In a template, the range of
    /// the `endfor` directive.
    public let closeRange: HCLRange

    /// Creates a `for` expression.
    public init(
      keyVariable: String?, valueVariable: String, collectionExpression: any Expression,
      keyExpression: (any Expression)?, valueExpression: any Expression,
      conditionExpression: (any Expression)?, groupsValuesByKey: Bool = false,
      range: HCLRange = .unknown,
      openRange: HCLRange = .unknown, closeRange: HCLRange = .unknown
    ) {
      self.keyVariable = keyVariable
      self.valueVariable = valueVariable
      self.collectionExpressionSlot = ReleaseSlot(collectionExpression)
      self.keyExpressionSlot = ReleaseSlot(keyExpression)
      self.valueExpressionSlot = ReleaseSlot(valueExpression)
      self.conditionExpressionSlot = ReleaseSlot(conditionExpression)
      self.groupsValuesByKey = groupsValuesByKey
      self.range = range
      self.openRange = openRange
      self.closeRange = closeRange
    }

    /// A child of the context with the iteration variables.
    private func childContext(
      _ context: HCLEvaluationContext?, key: CtyValue, value: CtyValue, hidden: Bool = false
    ) -> HCLEvaluationContext {
      var variables: [String: CtyValue] = [:]
      if let keyVariable {
        variables[keyVariable] = key
      }
      variables[valueVariable] = value
      var child = HCLEvaluationContext.child(of: context, variables: variables)
      if hidden { child.hideVariables() }
      return child
    }

    private func diagnostic(
      _ summary: String, _ detail: String, _ expression: any Expression,
      _ context: HCLEvaluationContext?
    ) -> HCLDiagnostic {
      HCLDiagnostic.error(
        summary, detail: detail, subject: expression.range,
        context: range, expression: expression, evaluationContext: context)
    }

    func evaluate(_ context: HCLEvaluationContext?) -> Trampoline<Evaluation> {
      HCLSyntax.evaluate(collectionExpression, context).then { result in
        let (collection, collectionDiagnostics) = result.pair
        var diagnostics = collectionDiagnostics
        var marks = CtyValueMarks()

        if collection.isNull {
          diagnostics.append(
            self.diagnostic(
              "Iteration over null value",
              "A null value cannot be used as the collection in a 'for' expression.",
              self.collectionExpression, context))
          return .value(HCLResult(.dynamic, diagnostics: diagnostics))
        }
        if collection.type == .dynamic {
          return .value(HCLResult(.dynamic, diagnostics: diagnostics))
        }

        // A marked value cannot give its elements, so unmark it first.
        let (collectionValue, collectionMarks) = collection.unmarked()
        marks.formUnion(collectionMarks)
        if !collectionValue.canIterateElements {
          diagnostics.append(
            self.diagnostic(
              "Iteration over non-iterable value",
              "A value of type \(collectionValue.type.friendlyName) cannot be used as the collection in a 'for' expression.",
              self.collectionExpression, context))
          return .value(HCLResult(.dynamic, diagnostics: diagnostics))
        }

        // The marks of the condition, for an early unknown result.
        var conditionMarks = CtyValueMarks()

        // An early check of the type of the condition. It is not complete,
        // as the condition can be unknown until it has real values, but it
        // catches simple cases without an error for each element.
        let precheck: Trampoline<Bool>
        if let condition = self.conditionExpression {
          let child = self.childContext(context, key: .dynamic, value: .dynamic)
          precheck = HCLSyntax.evaluate(condition, child).map { result in
            let (result, conditionDiagnostics) = result.pair
            diagnostics.append(contentsOf: conditionDiagnostics)
            if result.isNull {
              diagnostics.append(
                self.diagnostic(
                  "Condition is null", "The value of the 'if' clause must not be null.",
                  condition, context))
              return false
            }
            conditionMarks = result.unmarked().marks
            do {
              _ = try result.converted(to: .bool)
            } catch {
              diagnostics.append(
                self.diagnostic(
                  "Invalid 'for' condition", "The 'if' clause value is invalid: \(error).",
                  condition, context))
              return false
            }
            return !conditionDiagnostics.hasErrors
          }
        } else {
          precheck = .value(true)
        }

        return precheck.then { valid in
          guard valid else { return .value(HCLResult(.dynamic, diagnostics: diagnostics)) }
          if !collectionValue.isKnown {
            return .value(
              HCLResult(CtyValue.dynamic.withMarks(marks, conditionMarks), diagnostics: diagnostics)
            )
          }
          return self.iterate(collectionValue, context, diagnostics, marks)
        }
      }
    }

    /// The result from the elements of a known collection.
    private func iterate(
      _ collection: CtyValue, _ context: HCLEvaluationContext?, _ diagnostics: HCLDiagnostics,
      _ marks: CtyValueMarks
    ) -> Trampoline<Evaluation> {
      .later {
        var diagnostics = diagnostics
        var marks = marks
        let makesObject = self.keyExpression != nil
        var attributes: [String: CtyValue] = [:]
        var groups: [String: [CtyValue]] = [:]
        var tupleValues: [CtyValue] = []
        var known = true
        // The elements of a marked collection do not have its marks, so a
        // diagnostic must not show them.
        let hidden =
          !marks.isEmpty || context?.hidesVariable(of: self.collectionExpression) == true

        return Trampoline.forEach(collection.elements) { key, value in
          let child = self.childContext(context, key: key, value: value, hidden: hidden)

          let include: Trampoline<Bool>
          if let condition = self.conditionExpression {
            include = HCLSyntax.evaluate(condition, child).map { result in
              let (raw, conditionDiagnostics) = result.pair
              diagnostics.append(contentsOf: conditionDiagnostics)
              if raw.isNull {
                if known {
                  diagnostics.append(
                    self.diagnostic(
                      "Invalid 'for' condition", "The value of the 'if' clause must not be null.",
                      condition, child))
                }
                known = false
                return false
              }
              marks.formUnion(raw.unmarked().marks)

              // A tuple checks for an unknown value before the type. An
              // object checks the type first.
              if !makesObject && !raw.isKnown {
                // The result is unknown, but the iteration goes on for the
                // diagnostics of the other elements.
                known = false
                return false
              }

              let included: CtyValue
              do {
                included = try raw.converted(to: .bool)
              } catch {
                if known {
                  diagnostics.append(
                    self.diagnostic(
                      "Invalid 'for' condition", "The 'if' clause value is invalid: \(error).",
                      condition, child))
                }
                known = false
                return false
              }
              if !included.isKnown {
                known = false
                return false
              }
              return isTrue(included.unmarked().value)
            }
          } else {
            include = .value(true)
          }

          return include.then { included in
            guard included else { return .done }
            guard let keyExpression = self.keyExpression else {
              return HCLSyntax.evaluate(self.valueExpression, child).map { result in
                let (value, valueDiagnostics) = result.pair
                diagnostics.append(contentsOf: valueDiagnostics)
                tupleValues.append(value)
              }
            }

            return HCLSyntax.evaluate(keyExpression, child).then { result in
              let (rawKey, keyDiagnostics) = result.pair
              diagnostics.append(contentsOf: keyDiagnostics)
              if rawKey.isNull {
                if known {
                  diagnostics.append(
                    self.diagnostic(
                      "Invalid object key",
                      "Key expression in 'for' expression must not produce a null value.",
                      keyExpression, child))
                }
                known = false
                return .done
              }
              marks.formUnion(rawKey.unmarked().marks)

              if !rawKey.isKnown {
                known = false
                return .done
              }

              let stringKey: String
              do {
                stringKey = try rawKey.converted(to: .string).unmarked().value.stringValue
              } catch {
                if known {
                  diagnostics.append(
                    self.diagnostic(
                      "Invalid object key",
                      "The key expression produced an invalid result: \(error).", keyExpression,
                      child))
                }
                known = false
                return .done
              }

              return HCLSyntax.evaluate(self.valueExpression, child).map { result in
                let (value, valueDiagnostics) = result.pair
                diagnostics.append(contentsOf: valueDiagnostics)
                if self.groupsValuesByKey {
                  groups[stringKey, default: []].append(value)
                } else if attributes[stringKey] != nil {
                  // The marks are those of the collection, the conditions
                  // and the keys. A marked key can be sensitive, so the
                  // diagnostic has no context, whose variables can have the
                  // same value.
                  let isHidden = !marks.isEmpty || child.hidesVariable(of: keyExpression)
                  let key = isHidden ? "the same key" : "the key \(quoteString(stringKey))"
                  diagnostics.append(
                    self.diagnostic(
                      "Duplicate object key",
                      "Two different items produced \(key) in this 'for' expression. If duplicates are expected, use the ellipsis (...) after the value expression to enable grouping by key.",
                      keyExpression, isHidden ? nil : child))
                } else {
                  attributes[stringKey] = value
                }
              }
            }
          }
        }.map { _ in
          if !known {
            return HCLResult(CtyValue.dynamic.withMarks(marks), diagnostics: diagnostics)
          }
          if !makesObject {
            return HCLResult(CtyValue.tuple(tupleValues).withMarks(marks), diagnostics: diagnostics)
          }
          if self.groupsValuesByKey {
            attributes = groups.mapValues { CtyValue.tuple($0) }
          }
          return HCLResult(CtyValue.object(attributes).withMarks(marks), diagnostics: diagnostics)
        }
      }
    }

    /// The range of the opening bracket or brace.
    public var startRange: HCLRange { openRange }

    /// The collection, then the key, value and condition expressions, each
    /// in a ``ChildScope`` with the names of the iteration variables.
    /// The child nodes, in order.
    public var children: [any Node] {
      let names = localNames
      let scoped = [keyExpression, valueExpression, conditionExpression].compactMap { $0 }
      return [collectionExpression]
        + scoped.map { ChildScope(localNames: names, expression: $0) as any Node }
    }

    /// The names of the iteration variables, which are local to the key,
    /// value and condition expressions. An empty name is left out.
    var localNames: Set<String> {
      var names: Set<String> = []
      if let keyVariable, !keyVariable.isEmpty {
        names.insert(keyVariable)
      }
      if !valueVariable.isEmpty {
        names.insert(valueVariable)
      }
      return names
    }
  }
}
