import Cty

// The specs of objects, tuples and single values.

/// A spec whose value is an object with one attribute for each key, the
/// value of the spec of the key.
struct ObjectSpec {
  let specs: [String: HCLSpec]
}

/// A spec whose value is a tuple with one element for each spec, the
/// value of that spec.
struct TupleSpec {
  let specs: [HCLSpec]
}

extension ObjectSpec: SpecImplementation {
  // The keys are sorted, so that the order is stable.
  private var sortedSpecs: [(key: String, value: HCLSpec)] {
    specs.sorted { $0.key < $1.key }
  }

  func visitSameBodyChildren(_ visit: (HCLSpec) -> Void) {
    for (_, spec) in sortedSpecs { visit(spec) }
  }

  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    var values: [String: CtyValue] = [:]
    var diagnostics = HCLDiagnostics()
    for (key, spec) in sortedSpecs {
      let (value, keyDiagnostics) = spec.implementation.decode(
        content, blockLabels, context
      ).pair
      values[key] = value
      diagnostics.append(contentsOf: keyDiagnostics)
    }
    return HCLResult(.object(values), diagnostics: diagnostics)
  }

  func impliedType() -> CtyType {
    .object(specs.mapValues { $0.implementation.impliedType() })
  }

  func sourceRange(_ content: HCLBodyContent, _ blockLabels: [BlockLabel]) -> HCLRange {
    // A caller already has the range of the whole body.
    content.missingItemRange
  }
}

extension TupleSpec: SpecImplementation {
  func visitSameBodyChildren(_ visit: (HCLSpec) -> Void) {
    for spec in specs { visit(spec) }
  }

  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    var values: [CtyValue] = []
    var diagnostics = HCLDiagnostics()
    for spec in specs {
      let (value, elementDiagnostics) = spec.implementation.decode(
        content, blockLabels, context
      ).pair
      values.append(value)
      diagnostics.append(contentsOf: elementDiagnostics)
    }
    return HCLResult(.tuple(values), diagnostics: diagnostics)
  }

  func impliedType() -> CtyType {
    .tuple(specs.map { $0.implementation.impliedType() })
  }

  func sourceRange(_ content: HCLBodyContent, _ blockLabels: [BlockLabel]) -> HCLRange {
    content.missingItemRange
  }
}

/// A spec whose value is the value of an attribute of the body,
/// converted to a type. A value that does not convert gives a
/// diagnostic.
///
/// If the type is a capsule type with a custom expression decoder
/// (``HCLCustomDecode``), that decoder gives the
/// value from the expression of the attribute.
struct AttributeSpec {
  let name: String
  let type: CtyType
  let isRequired: Bool
}

/// A spec whose value is a fixed value. It ignores the body.
struct ConstantSpec {
  let value: CtyValue
}

/// A spec whose value is the value of an expression. It ignores the
/// body.
struct ExpressionSpec {
  let expression: any HCLExpression
}

extension AttributeSpec: SpecImplementation {
  func variablesNeeded(_ content: HCLBodyContent) -> [HCLTraversal] {
    content.attributes[name]?.expression.variables ?? []
  }

  func attributeSchemata() -> [HCLAttributeSchema] {
    [HCLAttributeSchema(name: name, isRequired: isRequired)]
  }

  func sourceRange(_ content: HCLBodyContent, _ blockLabels: [BlockLabel]) -> HCLRange {
    content.attributes[name]?.expression.range ?? content.missingItemRange
  }

  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    guard let attribute = content.attributes[name] else {
      // The content already has a diagnostic if the attribute is required.
      return HCLResult(.null(type.withoutOptionalAttributes()))
    }

    if let decoder = HCLCustomDecode.decoder(for: type) {
      let (value, diagnostics) = decoder(attribute.expression, context).pair
      return HCLResult(
        value ?? .unknown(type.withoutOptionalAttributes()), diagnostics: diagnostics)
    }

    var (value, diagnostics) = attribute.expression.evaluate(in: context).pair
    do {
      value = try value.converted(to: type)
    } catch {
      let expressionRange = attribute.expression.range
      diagnostics.append(
        .error(
          "Incorrect attribute value type",
          detail: "Inappropriate value for attribute \(quoteString(name)): \(error).",
          subject: expressionRange,
          context: attribute.nameRange.extended(to: expressionRange),
          expression: attribute.expression, evaluationContext: context))
      // An unknown value of the right type, so that the incomplete result
      // is still of use for some analysis.
      value = .unknown(type.withoutOptionalAttributes())
    }
    return HCLResult(value, diagnostics: diagnostics)
  }

  func impliedType() -> CtyType { type }
}

extension ConstantSpec: SpecImplementation {
  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    HCLResult(value)
  }

  func impliedType() -> CtyType { value.type }

  func sourceRange(_ content: HCLBodyContent, _ blockLabels: [BlockLabel]) -> HCLRange {
    // A literal has no sensible range.
    HCLRange(filename: "<unknown>")
  }
}

extension ExpressionSpec: SpecImplementation {
  func variablesNeeded(_ content: HCLBodyContent) -> [HCLTraversal] {
    expression.variables
  }

  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    expression.evaluate(in: context)
  }

  func impliedType() -> CtyType {
    // The type is not known before the evaluation.
    .dynamic
  }

  func sourceRange(_ content: HCLBodyContent, _ blockLabels: [BlockLabel]) -> HCLRange {
    expression.range
  }
}
