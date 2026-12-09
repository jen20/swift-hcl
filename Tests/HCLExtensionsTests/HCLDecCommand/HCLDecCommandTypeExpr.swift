import Cty
import HCL

extension HCLDecCommand {
  /// The capsule type of a type value, which the type expressions of a
  /// spec file evaluate to.
  static let typeType = CtyType.capsule("type", CtyType.self)

  /// The context of a type expression: the primitive types as variables,
  /// and the type constructors as functions.
  static let typeEvalContext = HCLEvaluationContext(
    variables: [
      "string": wrapType(.string),
      "bool": wrapType(.bool),
      "number": wrapType(.number),
      "any": wrapType(.dynamic),
    ],
    functions: [
      "list": collectionTypeFunction { .list($0) },
      "set": collectionTypeFunction { .set($0) },
      "map": collectionTypeFunction { .map($0) },
      "tuple": CtyFunction(
        parameters: [CtyFunction.Parameter(name: "element_types", type: .list(typeType))],
        returning: typeType,
        implementation: { args, _ in
          var elementTypes: [CtyType] = []
          for (_, wrapped) in args[0].elements {
            elementTypes.append(unwrapType(wrapped))
          }
          return wrapType(.tuple(elementTypes))
        }),
      "object": CtyFunction(
        parameters: [CtyFunction.Parameter(name: "attribute_types", type: .map(typeType))],
        returning: typeType,
        implementation: { args, _ in
          var attributeTypes: [String: CtyType] = [:]
          for (name, wrapped) in args[0].elements {
            attributeTypes[name.stringValue] = unwrapType(wrapped)
          }
          return wrapType(.object(attributeTypes))
        }),
    ])

  private static func collectionTypeFunction(
    _ make: @escaping @Sendable (CtyType) -> CtyType
  ) -> CtyFunction {
    CtyFunction(
      parameters: [CtyFunction.Parameter(name: "element_type", type: typeType)],
      returning: typeType,
      implementation: { args, _ in wrapType(make(unwrapType(args[0]))) })
  }

  /// Evaluates a type expression of a spec file. A null result, such as
  /// from a missing attribute, is the dynamic pseudo-type.
  static func evalTypeExpression(
    _ expression: any HCLExpression
  ) -> HCLResult<CtyType> {
    var (result, diagnostics) = expression.evaluate(in: typeEvalContext).pair
    if result.isNull {
      return HCLResult(.dynamic, diagnostics: diagnostics)
    }
    if result.type != typeType {
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Invalid type expression",
          detail: "A type is required, not \(result.type.friendlyName)."))
      return HCLResult(.dynamic, diagnostics: diagnostics)
    }
    return HCLResult(unwrapType(result), diagnostics: diagnostics)
  }

  static func wrapType(_ type: CtyType) -> CtyValue {
    .capsule(typeType, type)
  }

  static func unwrapType(_ value: CtyValue) -> CtyType {
    value.encapsulatedValue as! CtyType
  }
}
