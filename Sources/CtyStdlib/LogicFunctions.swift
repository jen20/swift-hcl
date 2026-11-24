import Cty

extension CtyFunction {
  /// Applies the logical NOT operation to the given boolean value.
  public static let not = CtyFunction(
    description: "Applies the logical NOT operation to the given boolean value.",
    parameters: [
      .init(name: "val", type: .bool, accepting: [.dynamicType, .marks])
    ],
    returning: .bool,
    refineResult: refineNonNull,
    implementation: { args, _ in args[0].not() }
  )

  /// Applies the logical AND operation to the given boolean values.
  public static let and = CtyFunction(
    description: "Applies the logical AND operation to the given boolean values.",
    parameters: [
      .init(name: "a", type: .bool, accepting: [.dynamicType, .marks]),
      .init(name: "b", type: .bool, accepting: [.dynamicType, .marks]),
    ],
    returning: .bool,
    refineResult: refineNonNull,
    implementation: { args, _ in args[0].and(args[1]) }
  )

  /// Applies the logical OR operation to the given boolean values.
  public static let or = CtyFunction(
    description: "Applies the logical OR operation to the given boolean values.",
    parameters: [
      .init(name: "a", type: .bool, accepting: [.dynamicType, .marks]),
      .init(name: "b", type: .bool, accepting: [.dynamicType, .marks]),
    ],
    returning: .bool,
    refineResult: refineNonNull,
    implementation: { args, _ in args[0].or(args[1]) }
  )
}
