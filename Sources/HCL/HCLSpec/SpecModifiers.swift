import Cty

// The specs that change the value of another spec.

/// A spec that decodes a primary spec, and a default spec if the value
/// of the primary spec is null.
///
/// The two specs must have the same implied type, or the result is
/// undefined. What the default spec requires, such as a required
/// attribute, applies even if the primary value is not null. The default
/// spec must not describe a nested block.
struct DefaultSpec {
  let primary: HCLSpec
  let `default`: HCLSpec
}

/// A spec that evaluates an expression with the value of a wrapped spec
/// in a variable.
///
/// The implied type is the type of the expression with an unknown value
/// of the implied type of the wrapped spec, so it can be imprecise.
struct TransformExpressionSpec {
  let wrapped: HCLSpec
  let expression: any HCLExpression
  let transformContext: HCLEvaluationContext?
  let variableName: String
}

/// A spec that calls a function of one argument with the value of a
/// wrapped spec.
///
/// The implied type is the return type of the function for the implied
/// type of the wrapped spec, so it can be imprecise. An error from the
/// function gives a diagnostic that the user cannot act on: the caller
/// must make sure that the function does not fail.
struct TransformFunctionSpec {
  let wrapped: HCLSpec
  let function: CtyFunction
}

/// A spec that adds refinements to the value of a wrapped spec.
///
/// Refinements narrow the range of an unknown value, and act as assertions
/// on a known value: a value that does not satisfy them triggers a
/// precondition failure. The wrapped spec, often a ``ValidateSpec``, must
/// ensure that its value meets them.
struct RefineValueSpec {
  let wrapped: HCLSpec
  let refine: @Sendable (inout CtyRefinements) -> Void
}

/// A spec that checks the value of a wrapped spec with a function of
/// the application.
///
/// A diagnostic of the function with no subject gets the range of the
/// wrapped spec.
struct ValidateSpec {
  let wrapped: HCLSpec
  let validate: @Sendable (CtyValue) -> HCLDiagnostics
}

extension DefaultSpec: SpecImplementation {
  func visitSameBodyChildren(_ visit: (HCLSpec) -> Void) {
    visit(primary)
    visit(`default`)
  }

  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    var (value, diagnostics) = primary.implementation.decode(
      content, blockLabels, context
    ).pair
    if value.isNull {
      let fallback = `default`.implementation.decode(content, blockLabels, context)
      value = fallback.value
      diagnostics.append(contentsOf: fallback.diagnostics)
    }
    return HCLResult(value, diagnostics: diagnostics)
  }

  func impliedType() -> CtyType {
    primary.implementation.impliedType()
  }

  func attributeSchemata() -> [HCLAttributeSchema] {
    // Both specs, so that both values are in the content.
    primary.implementation.attributeSchemata()
      + `default`.implementation.attributeSchemata()
  }

  func blockHeaderSchemata() -> [HCLBlockHeaderSchema] {
    // Only the primary spec can describe a block, or nestedSpec could not
    // know which spec to give.
    primary.implementation.blockHeaderSchemata()
  }

  var blockContentSpec: HCLSpec? {
    primary.implementation.blockContentSpec
  }

  func sourceRange(_ content: HCLBodyContent, _ blockLabels: [BlockLabel]) -> HCLRange {
    // Which spec gives the value is not known here. The default is often
    // a literal with no useful range, so take the primary.
    primary.implementation.sourceRange(content, blockLabels)
  }
}

extension TransformExpressionSpec: SpecImplementation {
  func visitSameBodyChildren(_ visit: (HCLSpec) -> Void) {
    visit(wrapped)
  }

  /// A child of the transform context with only the variable.
  private func childContext(_ value: CtyValue) -> HCLEvaluationContext {
    // With no transform context, the child has no parent.
    let variables = [variableName: value]
    return HCLEvaluationContext.child(of: transformContext, variables: variables)
  }

  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    let (wrappedValue, diagnostics) = wrapped.implementation.decode(
      content, blockLabels, context
    ).pair
    if diagnostics.hasErrors {
      // The expression would likely give more errors that hide the cause.
      return HCLResult(
        .unknown(impliedType().withoutOptionalAttributes()), diagnostics: diagnostics)
    }
    let result = expression.evaluate(in: childContext(wrappedValue))
    return HCLResult(result.value, diagnostics: diagnostics + result.diagnostics)
  }

  func impliedType() -> CtyType {
    let wrappedType = wrapped.implementation.impliedType()
    return expression.evaluate(in: childContext(.unknown(wrappedType))).value.type
  }

  func sourceRange(_ content: HCLBodyContent, _ blockLabels: [BlockLabel]) -> HCLRange {
    // The wrapped range, which is not exact, but there is nothing better.
    wrapped.implementation.sourceRange(content, blockLabels)
  }
}

extension TransformFunctionSpec: SpecImplementation {
  func visitSameBodyChildren(_ visit: (HCLSpec) -> Void) {
    visit(wrapped)
  }

  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    var (wrappedValue, diagnostics) = wrapped.implementation.decode(
      content, blockLabels, context
    ).pair
    if diagnostics.hasErrors {
      // The function would likely give more errors that hide the cause.
      return HCLResult(
        .unknown(impliedType().withoutOptionalAttributes()), diagnostics: diagnostics)
    }
    do {
      wrappedValue = try function.call([wrappedValue])
    } catch {
      // A programming error of the application, not something that the
      // user can act on.
      diagnostics.append(
        .error(
          "Transform function failed",
          detail: "Decoder transform returned an error: \(error)",
          subject: sourceRange(content, blockLabels)))
      return HCLResult(
        .unknown(impliedType().withoutOptionalAttributes()), diagnostics: diagnostics)
    }
    return HCLResult(wrappedValue, diagnostics: diagnostics)
  }

  func impliedType() -> CtyType {
    let wrappedType = wrapped.implementation.impliedType()
    // A spec that is set up right does not fail here.
    return (try? function.returnType(for: [wrappedType])) ?? .dynamic
  }

  func sourceRange(_ content: HCLBodyContent, _ blockLabels: [BlockLabel]) -> HCLRange {
    wrapped.implementation.sourceRange(content, blockLabels)
  }
}

extension RefineValueSpec: SpecImplementation {
  func visitSameBodyChildren(_ visit: (HCLSpec) -> Void) {
    visit(wrapped)
  }

  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    let (wrappedValue, diagnostics) = wrapped.implementation.decode(
      content, blockLabels, context
    ).pair
    if diagnostics.hasErrors {
      return HCLResult(
        .unknown(impliedType().withoutOptionalAttributes()), diagnostics: diagnostics)
    }
    return HCLResult(wrappedValue.refined(refine), diagnostics: diagnostics)
  }

  func impliedType() -> CtyType {
    wrapped.implementation.impliedType()
  }

  func sourceRange(_ content: HCLBodyContent, _ blockLabels: [BlockLabel]) -> HCLRange {
    wrapped.implementation.sourceRange(content, blockLabels)
  }
}

extension ValidateSpec: SpecImplementation {
  func visitSameBodyChildren(_ visit: (HCLSpec) -> Void) {
    visit(wrapped)
  }

  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    var (wrappedValue, diagnostics) = wrapped.implementation.decode(
      content, blockLabels, context
    ).pair
    if diagnostics.hasErrors {
      wrappedValue = .unknown(impliedType().withoutOptionalAttributes())
      return HCLResult(wrappedValue, diagnostics: diagnostics)
    }
    for var diagnostic in validate(wrappedValue) {
      if diagnostic.subject == nil {
        diagnostic.subject = sourceRange(content, blockLabels)
      }
      diagnostics.append(diagnostic)
    }
    return HCLResult(wrappedValue, diagnostics: diagnostics)
  }

  func impliedType() -> CtyType {
    wrapped.implementation.impliedType()
  }

  func sourceRange(_ content: HCLBodyContent, _ blockLabels: [BlockLabel]) -> HCLRange {
    wrapped.implementation.sourceRange(content, blockLabels)
  }
}
