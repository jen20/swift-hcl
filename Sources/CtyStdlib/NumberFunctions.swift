// add, subtract, multiply, divide and modulo fail with an error for
// operands that have no number result, such as zero and an infinity. They
// pass on the errors of the CtyValue operations.

import Cty

extension CtyFunction {
  /// If the given number is negative then returns its positive
  /// equivalent, or otherwise returns the given number unchanged.
  public static let absolute = CtyFunction(
    description:
      "If the given number is negative then returns its positive equivalent, or otherwise returns the given number unchanged.",
    parameters: [
      .init(name: "num", type: .number, accepting: [.dynamicType, .marks])
    ],
    returning: .number,
    refineResult: refineNonNull,
    implementation: { args, _ in args[0].magnitude }
  )

  /// Returns the sum of the two given numbers.
  ///
  /// The call fails for infinities with opposite signs.
  public static let add = CtyFunction(
    description: "Returns the sum of the two given numbers.",
    parameters: numberPair,
    returning: .number,
    refineResult: refineNonNull,
    implementation: { args, _ in try args[0].adding(args[1]) }
  )

  /// Returns the difference between the two given numbers.
  ///
  /// The call fails for infinities with the same sign.
  public static let subtract = CtyFunction(
    description: "Returns the difference between the two given numbers.",
    parameters: numberPair,
    returning: .number,
    refineResult: refineNonNull,
    implementation: { args, _ in try args[0].subtracting(args[1]) }
  )

  /// Returns the product of the two given numbers.
  ///
  /// The call fails for zero and an infinity.
  public static let multiply = CtyFunction(
    description: "Returns the product of the two given numbers.",
    parameters: numberPair,
    returning: .number,
    refineResult: refineNonNull,
    implementation: { args, _ in try args[0].multiplied(by: args[1]) }
  )

  /// Divides the first given number by the second.
  ///
  /// A number other than zero divided by zero is an infinity. The call
  /// fails for zero divided by zero and for an infinity divided by an
  /// infinity.
  public static let divide = CtyFunction(
    description: "Divides the first given number by the second.",
    parameters: numberPair,
    returning: .number,
    refineResult: refineNonNull,
    implementation: { args, _ in try args[0].divided(by: args[1]) }
  )

  /// Divides the first given number by the second and then returns the
  /// remainder.
  ///
  /// The call fails for zero and an infinity. Only
  /// `CtyValue.positiveInfinity` and `CtyValue.negativeInfinity`
  /// themselves, or copies of them, count as an infinity in that check.
  /// Another infinity makes the call fail too, unless the divisor is zero.
  public static let modulo = CtyFunction(
    description: "Divides the first given number by the second and then returns the remainder.",
    parameters: numberPair,
    returning: .number,
    refineResult: refineNonNull,
    implementation: { args, _ in try args[0].truncatingRemainder(dividingBy: args[1]) }
  )

  /// Returns true if and only if the first number is greater than the
  /// second.
  public static let greaterThan = CtyFunction(
    description: "Returns true if and only if the first number is greater than the second.",
    parameters: comparisonPair,
    returning: .bool,
    refineResult: refineNonNull,
    implementation: { args, _ in args[0].isGreater(than: args[1]) }
  )

  /// Returns true if and only if the first number is greater than or
  /// equal to the second.
  public static let greaterThanOrEqualTo = CtyFunction(
    description:
      "Returns true if and only if the first number is greater than or equal to the second.",
    parameters: comparisonPair,
    returning: .bool,
    refineResult: refineNonNull,
    implementation: { args, _ in args[0].isGreaterThanOrEqual(to: args[1]) }
  )

  /// Returns true if and only if the first number is less than the
  /// second.
  public static let lessThan = CtyFunction(
    description: "Returns true if and only if the first number is less than the second.",
    parameters: comparisonPair,
    returning: .bool,
    refineResult: refineNonNull,
    implementation: { args, _ in args[0].isLess(than: args[1]) }
  )

  /// Returns true if and only if the first number is less than or equal
  /// to the second.
  public static let lessThanOrEqualTo = CtyFunction(
    description:
      "Returns true if and only if the first number is less than or equal to the second.",
    parameters: comparisonPair,
    returning: .bool,
    refineResult: refineNonNull,
    implementation: { args, _ in args[0].isLessThanOrEqual(to: args[1]) }
  )

  /// Multiplies the given number by -1.
  public static let negate = CtyFunction(
    description: "Multiplies the given number by -1.",
    parameters: [
      .init(name: "num", type: .number, accepting: [.dynamicType, .marks])
    ],
    returning: .number,
    refineResult: refineNonNull,
    implementation: { args, _ in args[0].negated() }
  )

  /// Returns the numerically smallest of all of the given numbers.
  ///
  /// The call fails without arguments.
  public static let min = CtyFunction(
    description: "Returns the numerically smallest of all of the given numbers.",
    variadicParameter: .init(name: "numbers", type: .number, accepting: .dynamicType),
    returning: .number,
    refineResult: refineNonNull,
    implementation: { args, _ in
      guard !args.isEmpty else { throw CtyError("must pass at least one number") }
      var min = CtyValue.positiveInfinity
      for num in args where num.isLess(than: min).boolValue {
        min = num
      }
      return min
    }
  )

  /// Returns the numerically greatest of all of the given numbers.
  ///
  /// The call fails without arguments.
  public static let max = CtyFunction(
    description: "Returns the numerically greatest of all of the given numbers.",
    variadicParameter: .init(name: "numbers", type: .number, accepting: .dynamicType),
    returning: .number,
    refineResult: refineNonNull,
    implementation: { args, _ in
      guard !args.isEmpty else { throw CtyError("must pass at least one number") }
      var max = CtyValue.negativeInfinity
      for num in args where num.isGreater(than: max).boolValue {
        max = num
      }
      return max
    }
  )

  /// Discards any fractional portion of the given number.
  ///
  /// It rounds towards zero: -1.5 becomes -1. The call fails for an
  /// infinity.
  public static let int = CtyFunction(
    description: "Discards any fractional portion of the given number.",
    parameters: [
      .init(name: "num", type: .number, accepting: .dynamicType)
    ],
    returning: .number,
    refineResult: refineNonNull,
    implementation: { args, _ in
      let number = args[0].bigFloatValue
      if number.isInteger { return args[0] }
      guard let integer = number.integer else {
        throw CtyError("can't truncate infinity to an integer")
      }
      return .number(BigNumber.Float(integer))
    }
  )

  /// Returns the smallest whole number that is greater than or equal to
  /// the given value.
  ///
  /// The result keeps the precision of the number.
  public static let ceil = CtyFunction(
    description:
      "Returns the smallest whole number that is greater than or equal to the given value.",
    parameters: [.init(name: "num", type: .number)],
    returning: .number,
    refineResult: refineNonNull,
    implementation: { args, _ in
      let number = args[0].bigFloatValue
      guard var integer = number.integer else { return args[0] }
      if number.integerAccuracy == .below { integer = integer + BigNumber.Integer(1) }
      return .number(BigNumber.Float(integer, precision: number.precision))
    }
  )

  /// Returns the greatest whole number that is less than or equal to the
  /// given value.
  ///
  /// The result keeps the precision of the number.
  public static let floor = CtyFunction(
    description:
      "Returns the greatest whole number that is less than or equal to the given value.",
    parameters: [.init(name: "num", type: .number)],
    returning: .number,
    refineResult: refineNonNull,
    implementation: { args, _ in
      let number = args[0].bigFloatValue
      guard var integer = number.integer else { return args[0] }
      if number.integerAccuracy == .above { integer = integer - BigNumber.Integer(1) }
      return .number(BigNumber.Float(integer, precision: number.precision))
    }
  )

  /// Returns the logarithm of the given number in the given base.
  ///
  /// It computes `log(num) / log(base)` with the nearest `Double` values.
  /// The call fails if the result is not a number, such as for a negative
  /// number.
  public static let log = CtyFunction(
    description: "Returns the logarithm of the given number in the given base.",
    parameters: [
      .init(name: "num", type: .number),
      .init(name: "base", type: .number),
    ],
    returning: .number,
    refineResult: refineNonNull,
    implementation: { args, _ in
      let num = try args[0].readDouble()
      let base = try args[1].readDouble()
      return try numberFloat(FloatMath.log(num) / FloatMath.log(base))
    }
  )

  /// Returns the given number raised to the given power (exponentiation).
  ///
  /// It computes with the nearest `Double` values. The call fails if the
  /// result is not a number, such as for a negative number and a power
  /// that is not a whole number.
  public static let pow = CtyFunction(
    description: "Returns the given number raised to the given power (exponentiation).",
    parameters: [
      .init(name: "num", type: .number),
      .init(name: "power", type: .number),
    ],
    returning: .number,
    refineResult: refineNonNull,
    implementation: { args, _ in
      let num = try args[0].readDouble()
      let power = try args[1].readDouble()
      return try numberFloat(FloatMath.pow(num, power))
    }
  )

  /// Returns 0 if the given number is zero, 1 if the given number is
  /// positive, or -1 if the given number is negative.
  ///
  /// The number must be a whole number in the range of `Int`.
  public static let signum = CtyFunction(
    description:
      "Returns 0 if the given number is zero, 1 if the given number is positive, or -1 if the given number is negative.",
    parameters: [.init(name: "num", type: .number)],
    returning: .number,
    refineResult: refineNonNull,
    implementation: { args, _ in
      let num = try args[0].readInt()
      return .number(num.signum())
    }
  )

  /// Parses the given string as a number of the given base, or raises an
  /// error if the string contains invalid characters.
  ///
  /// The base is from 2 to 62. The string is an optional sign, then
  /// digits: `0` to `9`, then `a` to `z`, then `A` to `Z`. For a base up
  /// to 36, upper-case and lower-case letters are the same digits.
  public static let parseInt = CtyFunction(
    description:
      "Parses the given string as a number of the given base, or raises an error if the string contains invalid characters.",
    parameters: [
      .init(name: "number", type: .dynamic),
      .init(name: "base", type: .number),
    ],
    returning: { args in
      guard args[0].type == .string else {
        throw CtyFunction.ArgumentError(
          index: 0, message: "first argument must be a string, not \(args[0].type.friendlyName)")
      }
      return .number
    },
    refineResult: refineNonNull,
    implementation: { args, _ in
      let numberString = args[0].stringValue
      let base: Int
      do {
        base = try args[1].readInt()
      } catch {
        throw CtyFunction.ArgumentError(index: 1, error)
      }
      guard (2...62).contains(base) else {
        throw CtyFunction.ArgumentError(
          index: 1, message: "base must be a whole number between 2 and 62 inclusive")
      }
      guard let num = BigNumber.Integer(numberString, base: base) else {
        throw CtyFunction.ArgumentError(
          index: 0, message: "cannot parse \(quoteString(numberString)) as a base \(base) integer")
      }
      return .number(BigNumber.Float(num))
    }
  )

  /// The two parameters of the arithmetic functions.
  private static let numberPair: [CtyFunction.Parameter] = [
    .init(name: "a", type: .number, accepting: .dynamicType),
    .init(name: "b", type: .number, accepting: .dynamicType),
  ]

  /// The two parameters of the comparison functions.
  private static let comparisonPair: [CtyFunction.Parameter] = [
    .init(name: "a", type: .number, accepting: [.unknown, .dynamicType, .marks]),
    .init(name: "b", type: .number, accepting: [.unknown, .dynamicType, .marks]),
  ]

  /// The number of a `Double`, or an error for a NaN.
  private static func numberFloat(_ value: Double) throws -> CtyValue {
    guard !value.isNaN else {
      throw CtyError("the result is not a number")
    }
    return .number(value)
  }
}
