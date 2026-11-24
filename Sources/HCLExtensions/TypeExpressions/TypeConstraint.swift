import Cty
import HCL

extension HCLTypeExpression {
  /// A capsule type whose values are type constraints.
  ///
  /// It implements `HCLCustomDecode.customExpressionDecoder` with
  /// ``typeConstraint(_:)``. So where the extension is supported, such as
  /// the arguments of function calls in the native syntax, a type
  /// expression can take the place of a value expression.
  public static let typeConstraintType = typeConstraints.type

  private static let typeConstraints = CtyCapsule<CtyType>(
    "type constraint",
    operations: .init(
      areEqual: { $0 == $1 },
      describe: { "type(\($0))" },
      extensionData: { key in
        guard key as? HCLCustomDecode.ExtensionKey == .customExpressionDecoder else {
          return nil
        }
        let decoder: HCLCustomDecode.DecoderFunction = { expression, _ in
          let (type, diagnostics) = typeConstraint(expression).pair
          if diagnostics.hasErrors {
            return HCLResult(nil, diagnostics: diagnostics)
          }
          return HCLResult(typeConstraintValue(type))
        }
        return decoder
      }))

  /// A value of ``typeConstraintType`` that holds the type.
  public static func typeConstraintValue(_ type: CtyType) -> CtyValue {
    typeConstraints(type)
  }

  /// The type of a value that ``typeConstraintValue(_:)`` made., or
  /// `nil` if the value is of another type, or is null, unknown or marked.
  public static func typeConstraint(from value: CtyValue) -> CtyType? {
    typeConstraints.wrappedValue(of: value)
  }
}

extension CtyFunction {
  /// A function that converts a value to a type:
  ///
  /// ```hcl
  /// convert(value, type_constraint)
  /// ```
  ///
  /// The type constraint is a type constraint expression, as
  /// ``HCLTypeExpression/typeConstraint(_:)`` reads it.
  ///
  /// It needs the customdecode extension of HCL, so it is not suitable
  /// outside HCL, or with a syntax that does not support customdecode for
  /// the arguments of function calls. The native syntax supports it.
  public static let convert = CtyFunction(
    parameters: [
      CtyFunction.Parameter(
        name: "value", type: .dynamic, accepting: [.null, .dynamicType]),
      CtyFunction.Parameter(name: "type", type: HCLTypeExpression.typeConstraintType),
    ],
    returning: { arguments in
      guard let wantType = HCLTypeExpression.typeConstraint(from: arguments[1]) else {
        throw CtyFunction.ArgumentError(index: 1, message: "a type is required")
      }
      do {
        return try arguments[0].converted(to: wantType).type
      } catch {
        throw CtyFunction.ArgumentError(index: 0, error)
      }
    },
    implementation: { arguments, returnType in
      do {
        return try arguments[0].converted(to: returnType)
      } catch {
        throw CtyFunction.ArgumentError(index: 0, error)
      }
    })
}
