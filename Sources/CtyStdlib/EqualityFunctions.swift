import Cty

extension CtyFunction {
  /// Returns true if the two given values are equal, or false otherwise.
  public static let equal = CtyFunction(
    description: "Returns true if the two given values are equal, or false otherwise.",
    parameters: [
      .init(
        name: "a", type: .dynamic, accepting: [.null, .unknown, .dynamicType]),
      .init(
        name: "b", type: .dynamic, accepting: [.null, .unknown, .dynamicType]),
    ],
    returning: .bool,
    refineResult: refineNonNull,
    implementation: { args, _ in args[0].isEqual(to: args[1]) }
  )

  /// Returns false if the two given values are equal, or true otherwise.
  public static let notEqual = CtyFunction(
    description: "Returns false if the two given values are equal, or true otherwise.",
    parameters: [
      .init(
        name: "a", type: .dynamic, accepting: [.null, .unknown, .dynamicType]),
      .init(
        name: "b", type: .dynamic, accepting: [.null, .unknown, .dynamicType]),
    ],
    returning: .bool,
    refineResult: refineNonNull,
    implementation: { args, _ in args[0].isEqual(to: args[1]).not() }
  )

  /// Returns the first of the given arguments that isn't null, or raises
  /// an error if there are no non-null arguments.
  ///
  /// The arguments must unify to one type, and the result has that type.
  public static let coalesce = CtyFunction(
    description:
      "Returns the first of the given arguments that isn't null, or raises an error if there are no non-null arguments.",
    variadicParameter: .init(
      name: "vals", type: .dynamic, accepting: [.null, .unknown, .dynamicType]),
    returning: { args in
      guard let (type, _) = CtyType.unified(args.map(\.type), allowing: .valueDependent) else {
        throw CtyError("all arguments must have the same type")
      }
      return type
    },
    refineResult: refineNonNull,
    implementation: { args, returnType in
      for arg in args {
        if !arg.isKnown { return .unknown(returnType) }
        if arg.isNull { continue }
        return try arg.converted(to: returnType)
      }
      throw CtyError("no non-null arguments")
    }
  )

  /// The refinement of the result of most functions: it is not null.
  static let refineNonNull: CtyFunction.Refiner = { $0.excludeNull() }
}
