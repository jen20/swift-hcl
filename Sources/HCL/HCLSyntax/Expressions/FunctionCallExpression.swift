import Cty

extension HCLSyntax {
  /// An expression that calls a function of the evaluation context, and
  /// gives its result.
  public final class FunctionCallExpression: Expression, EvaluatingExpression {
    /// The name of the function. A name in a namespace has `::` between
    /// its parts, such as `ns::name`.
    public let name: String

    /// The argument expressions.
    public var arguments: [any Expression] { argumentsSlot.value }

    private let argumentsSlot: ReleaseSlot<[any Expression]>

    /// Whether the last argument expands, with `...`: it must be a tuple,
    /// a list or a set, and each of its elements becomes one argument.
    public let expandsLastArgument: Bool

    /// The range of the function name.
    public let nameRange: HCLRange

    /// The range of the opening parenthesis.
    public let openParenRange: HCLRange

    /// The range of the closing parenthesis.
    public let closeParenRange: HCLRange

    /// Creates a function call expression.
    public init(
      name: String, arguments: [any Expression], expandsLastArgument: Bool = false,
      nameRange: HCLRange = .unknown, openParenRange: HCLRange = .unknown,
      closeParenRange: HCLRange = .unknown
    ) {
      self.name = name
      self.argumentsSlot = ReleaseSlot(arguments)
      self.expandsLastArgument = expandsLastArgument
      self.nameRange = nameRange
      self.openParenRange = openParenRange
      self.closeParenRange = closeParenRange
    }

    /// The range from the name to the closing parenthesis.
    public var range: HCLRange { nameRange.extended(to: closeParenRange) }

    /// The range from the name to the opening parenthesis.
    public var startRange: HCLRange { nameRange.extended(to: openParenRange) }

    func evaluate(_ context: HCLEvaluationContext?) -> Trampoline<Evaluation> {
      .later {
        switch self.lookUp(context) {
        case .failure(let diagnostics):
          return .value(HCLResult(.dynamic, diagnostics: diagnostics))
        case .success(let function):
          return self.call(function, context)
        }
      }
    }

    /// The function of the name in the context or its parents, or the
    /// diagnostic of a missing function.
    private func lookUp(_ context: HCLEvaluationContext?) -> Result<CtyFunction, HCLDiagnostics> {
      var hasFunctions = false
      var current = context
      while let this = current {
        if let functions = this.functions {
          hasFunctions = true
          if let function = functions[name] {
            return .success(function)
          }
        }
        current = this.parent
      }

      guard hasFunctions else {
        return .failure([
          .error(
            "Function calls not allowed",
            detail: "Functions may not be called here.",
            subject: range, expression: self, evaluationContext: context)
        ])
      }

      // The names come from the context itself, not its parents. They are
      // sorted, so that the order is stable.
      let available = (context?.functions ?? [:]).keys.sorted()

      // A name in a namespace is a string with :: between its parts. For a
      // call of such a name, the diagnostic tells an unknown namespace from
      // an unknown name in a known namespace.
      //
      // The parser makes sure that a name is identifiers with :: between
      // them, and nothing else.
      if let separator = lastNamespaceSeparator(name) {
        let namespace = String(decoding: name.utf8[..<separator], as: UTF8.self)
        let shortName = String(decoding: name.utf8[separator...], as: UTF8.self)
        let extra = UnknownFunction(name: shortName, namespace: namespace)
        let inNamespace = available.filter { $0.hasPrefix(namespace) }

        if inNamespace.isEmpty {
          // Suggestions of other namespaces are left out: people
          // are more likely to mistype a function name than a namespace.
          return .failure([
            .error(
              "Call to unknown function",
              detail: "There are no functions in namespace \(quoteString(namespace)).",
              subject: nameRange, context: range, expression: self, evaluationContext: context,
              extra: extra)
          ])
        }
        let suggestion =
          closeName(to: shortName, in: inNamespace)
          .map { " Did you mean \(namespace)\($0)?" } ?? ""
        return .failure([
          .error(
            "Call to unknown function",
            detail:
              "There is no function named \(quoteString(shortName)) in namespace \(namespace).\(suggestion)",
            subject: nameRange, context: range, expression: self, evaluationContext: context,
            extra: extra)
        ])
      }

      let suggestion = didYouMean(name, in: available) ?? ""
      return .failure([
        .error(
          "Call to unknown function",
          detail: "There is no function named \(quoteString(name)).\(suggestion)",
          subject: nameRange, context: range, expression: self, evaluationContext: context,
          extra: UnknownFunction(name: name))
      ])
    }

    /// What the expansion of the last argument gives.
    private enum Expansion {
      case arguments([any Expression], HCLDiagnostics)
      case result(Evaluation)
    }

    /// The arguments after the expansion of the last one, or the result of
    /// the call if the expansion decides it.
    private func expandedArguments(
      _ context: HCLEvaluationContext?, _ extra: FunctionCallFailure
    ) -> Trampoline<Expansion> {
      guard expandsLastArgument else {
        return .value(.arguments(arguments, []))
      }
      // The parser sets expandsLastArgument only with an argument.
      let expandExpression = arguments[arguments.count - 1]
      return HCLSyntax.evaluate(expandExpression, context).map { result in
        let (expandValue, expandDiagnostics) = result.pair
        var diagnostics = expandDiagnostics
        if expandDiagnostics.hasErrors {
          return .result(HCLResult(.dynamic, diagnostics: diagnostics))
        }

        let nullDiagnostic = HCLDiagnostic.error(
          "Invalid expanding argument value",
          detail: "The expanding argument (indicated by ...) must not be null.",
          subject: expandExpression.range, context: self.range, expression: expandExpression,
          evaluationContext: context, extra: extra)

        let type = expandValue.type
        if type == .dynamic {
          if expandValue.isNull {
            diagnostics.append(nullDiagnostic)
          }
          return .result(HCLResult(.dynamic, diagnostics: diagnostics))
        }
        guard type.isTupleType || type.isListType || type.isSetType else {
          diagnostics.append(
            .error(
              "Invalid expanding argument value",
              detail:
                "The expanding argument (indicated by ...) must be of a tuple, list, or set type.",
              subject: expandExpression.range, context: self.range,
              expression: expandExpression, evaluationContext: context, extra: extra))
          return .result(HCLResult(.dynamic, diagnostics: diagnostics))
        }
        if expandValue.isNull {
          diagnostics.append(nullDiagnostic)
          return .result(HCLResult(.dynamic, diagnostics: diagnostics))
        }
        if !expandValue.isKnown {
          return .result(HCLResult(.dynamic, diagnostics: diagnostics))
        }

        // The marks of the collection go onto each element, so that they
        // pass on to the function.
        let (collection, marks) = expandValue.unmarked()
        var expanded = Array(self.arguments.dropLast())
        expanded.reserveCapacity(expanded.count + collection.elementCount)
        for (_, element) in collection.elements {
          expanded.append(
            LiteralValueExpression(value: element.withMarks(marks), range: expandExpression.range))
        }
        return .arguments(expanded, diagnostics)
      }
    }

    private func call(_ function: CtyFunction, _ context: HCLEvaluationContext?) -> Trampoline<
      Evaluation
    > {
      let extra = FunctionCallFailure(functionName: name)
      let parameters = function.parameters
      let variadicParameter = function.variadicParameter

      return expandedArguments(context, extra).then { expanded in
        let arguments: [any Expression]
        var diagnostics: HCLDiagnostics
        switch expanded {
        case .result(let result):
          return .value(result)
        case .arguments(let expandedArguments, let expandDiagnostics):
          (arguments, diagnostics) = (expandedArguments, expandDiagnostics)
        }

        if arguments.count < parameters.count {
          let missing = parameters[arguments.count]
          let qualifier = variadicParameter != nil ? " at least" : ""
          return .value(
            HCLResult(
              .dynamic,
              diagnostics: [
                .error(
                  "Not enough function arguments",
                  detail:
                    "Function \(quoteString(self.name)) expects\(qualifier) \(parameters.count) argument(s). Missing value for \(quoteString(missing.name)).",
                  subject: self.closeParenRange, context: self.range, expression: self,
                  evaluationContext: context, extra: extra)
              ]))
        }

        if variadicParameter == nil && arguments.count > parameters.count {
          return .value(
            HCLResult(
              .dynamic,
              diagnostics: [
                .error(
                  "Too many function arguments",
                  detail:
                    "Function \(quoteString(self.name)) expects only \(parameters.count) argument(s).",
                  subject: arguments[parameters.count].startRange, context: self.range,
                  expression: self, evaluationContext: context, extra: extra)
              ]))
        }

        var values: [CtyValue] = []
        values.reserveCapacity(arguments.count)
        return Trampoline.forEach(arguments.enumerated()) { index, argument in
          // The counts above make sure that a parameter is here.
          let parameter = index < parameters.count ? parameters[index] : variadicParameter!

          if let decode = HCLCustomDecode.decoder(for: parameter.type) {
            let (value, argumentDiagnostics) = decode(argument, context).pair
            diagnostics.append(contentsOf: argumentDiagnostics)
            values.append(value ?? .unknown(parameter.type))
            return .done
          }

          return HCLSyntax.evaluate(argument, context).map { result in
            let (value, argumentDiagnostics) = result.pair
            diagnostics.append(contentsOf: argumentDiagnostics)
            do {
              values.append(try value.converted(to: parameter.type))
            } catch {
              diagnostics.append(
                .error(
                  "Invalid function argument",
                  detail: "Invalid value for \(quoteString(parameter.name)) parameter: \(error).",
                  subject: argument.startRange, context: self.range, expression: argument,
                  evaluationContext: context, extra: extra))
              values.append(value)
            }
          }
        }.map { _ in
          if diagnostics.hasErrors {
            // A call with bad arguments would likely give a confusing
            // error.
            return HCLResult(.dynamic, diagnostics: diagnostics)
          }
          return self.finishCall(
            function, values, arguments, parameters, variadicParameter, diagnostics, extra,
            context)
        }
      }
    }

    private func finishCall(
      _ function: CtyFunction, _ values: [CtyValue], _ arguments: [any Expression],
      _ parameters: [CtyFunction.Parameter], _ variadicParameter: CtyFunction.Parameter?,
      _ diagnostics: HCLDiagnostics, _ extra: FunctionCallFailure,
      _ context: HCLEvaluationContext?
    ) -> Evaluation {
      var diagnostics = diagnostics
      do {
        return HCLResult(try function.call(values), diagnostics: diagnostics)
      } catch {
        // The diagnostic extra also gives the error of the call itself.
        var extra = extra
        extra.error = error

        if let argumentError = error as? CtyFunction.ArgumentError {
          let index = argumentError.index
          // A custom function can give any index, also a negative one.
          let parameter: CtyFunction.Parameter? =
            if parameters.indices.contains(index) {
              parameters[index]
            } else if index >= parameters.count {
              variadicParameter
            } else {
              nil
            }
          if let parameter, arguments.indices.contains(index) {
            diagnostics.append(
              .error(
                "Invalid function argument",
                detail:
                  "Invalid value for \(quoteString(parameter.name)) parameter: \(argumentError.message).",
                subject: arguments[index].startRange, context: range,
                expression: arguments[index], evaluationContext: context, extra: extra))
          } else if let parameter {
            // The function has a bug: its argument error has an index
            // that the call does not have. Here it likely means the
            // variadic parameter with no arguments, so the diagnostic can
            // name it, but its range is the whole call.
            diagnostics.append(
              .error(
                "Invalid function argument",
                detail:
                  "Invalid value for \(quoteString(parameter.name)) parameter: \(argumentError.message).",
                subject: range, expression: self, evaluationContext: context, extra: extra))
          } else {
            // The index is not one of the declared parameters, so the
            // diagnostic is a generic error.
            diagnostics.append(callError(error, context, extra))
          }
        } else {
          diagnostics.append(callError(error, context, extra))
        }
        return HCLResult(.dynamic, diagnostics: diagnostics)
      }
    }

    private func callError(
      _ error: any Error, _ context: HCLEvaluationContext?, _ extra: FunctionCallFailure
    ) -> HCLDiagnostic {
      HCLDiagnostic.error(
        "Error in function call",
        detail: "Call to function \(quoteString(name)) failed: \(error).",
        subject: startRange, context: range, expression: self, evaluationContext: context,
        extra: extra)
    }

    /// The child nodes, in order.
    public var children: [any Node] { arguments }
  }

  /// The details of a diagnostic about a call of a function that exists.
  public struct FunctionCallFailure: HCLDiagnosticExtra {
    /// The name of the function.
    public var functionName: String

    /// The error that the function gave, or `nil` if HCL found the problem
    /// before it called the function.
    public var error: (any Error)?

    /// Creates the details of a failed call.
    public init(functionName: String, error: (any Error)? = nil) {
      self.functionName = functionName
      self.error = error
    }
  }

  /// The details of a diagnostic about a call of a function that does not
  /// exist.
  public struct UnknownFunction: HCLDiagnosticExtra {
    /// The name of the function, without its namespace.
    public var name: String

    /// The namespace of the function, with its trailing `::`, or `nil` for a
    /// name with no namespace.
    public var namespace: String?

    /// Creates the details of a call of a function that does not exist.
    public init(name: String, namespace: String? = nil) {
      self.name = name
      self.namespace = namespace
    }
  }
}

/// The index after the last `::` in the name, or `nil` if it has none.
private func lastNamespaceSeparator(_ name: String) -> String.UTF8View.Index? {
  let utf8 = name.utf8
  var index = utf8.endIndex
  while index > utf8.startIndex {
    let previous = utf8.index(before: index)
    if previous > utf8.startIndex, utf8[previous] == UInt8(ascii: ":"),
      utf8[utf8.index(before: previous)] == UInt8(ascii: ":")
    {
      return index
    }
    index = previous
  }
  return nil
}

extension HCLSyntax.FunctionCallExpression {
  /// The function name, the argument expressions and their ranges.
  public var staticCall: HCLStaticCall? {
    HCLStaticCall(
      name: name, nameRange: nameRange, arguments: arguments,
      argumentsRange: openParenRange.extended(to: closeParenRange))
  }
}
