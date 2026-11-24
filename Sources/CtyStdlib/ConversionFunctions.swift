import Cty

extension CtyFunction {
  /// A "to..." function, like "tostring", which converts its argument to
  /// a specific type or type kind.
  ///
  /// The type can be any type constraint that `CtyConvert` accepts. For
  /// example, `.list(.dynamic)` means "list of any single type",
  /// and the function then unifies the element types of a tuple.
  public static func converting(to wantType: CtyType) -> CtyFunction {
    CtyFunction(
      description:
        "Converts the given value to \(wantType.friendlyName), or raises an error if that conversion is impossible.",
      parameters: [
        // The parameter is of the dynamic type rather than the wanted
        // type, so that all values pass through the function API verbatim
        // and the type function and the implementation can give messages
        // for an explicit conversion. The function system gives messages
        // for an implicit conversion.
        .init(name: "v", type: .dynamic, accepting: [.null, .dynamicType])
      ],
      returning: { args in
        let gotType = args[0].type
        if gotType == wantType {
          return wantType
        }
        if CtyConversion(from: gotType, to: wantType, allowing: .valueDependent) == nil {
          // Some trickier cases get specialized errors.
          let message =
            if gotType.isTupleType && wantType.isTupleType {
              "incompatible tuple type for conversion: \(gotType.conversionFailureReason(to: wantType))"
            } else if gotType.isObjectType && wantType.isObjectType {
              "incompatible object type for conversion: \(gotType.conversionFailureReason(to: wantType))"
            } else {
              "cannot convert \(gotType.friendlyName) to \(wantType.friendlyNameForConstraint)"
            }
          throw CtyFunction.ArgumentError(index: 0, message: message)
        }
        return wantType
      },
      implementation: { args, returnType in
        // The argument does not allow unknowns, so it is known here, but it
        // can be null.
        do {
          return try args[0].converted(to: returnType)
        } catch {
          // The type function allows an unsafe conversion, so the
          // conversion can still fail here. For example, the string "a"
          // passes the type check for bool, but it is neither "true" nor
          // "false".
          let gotType = args[0].type
          // Only a string is quoted.
          let what = { args[0].isNull ? "string" : quoteString(args[0].stringValue) }
          let message =
            if gotType == .string && wantType == .bool {
              #"cannot convert \#(what()) to bool; only the strings "true" or "false" are allowed"#
            } else if gotType == .string && wantType == .number {
              "cannot convert \(what()) to number; given string must be a decimal representation of a number"
            } else {
              "cannot convert \(gotType.friendlyName) to \(wantType.friendlyNameForConstraint)"
            }
          throw CtyFunction.ArgumentError(index: 0, message: message)
        }
      }
    )
  }

  /// Returns the given value verbatim if it is non-null, or raises an
  /// error if it's null.
  ///
  /// This can help where the automatic refinement of nullability isn't
  /// precise enough: the result is not null, so a comparison with null
  /// can give a known result even if the value is unknown.
  public static let assertNotNull = CtyFunction(
    description:
      "Returns the given value verbatim if it is non-null, or raises an error if it's null.",
    parameters: [
      // The parameter does not allow null, so the function system rejects
      // a null argument before the implementation.
      .init(name: "v", type: .dynamic)
    ],
    returning: { args in args[0].type },
    refineResult: refineNonNull,
    implementation: { args, _ in args[0] }
  )
}
