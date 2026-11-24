import Foundation

extension CtyValue {
  /// A value of type bool.
  public static func bool(_ value: Bool) -> CtyValue {
    value ? .true : .false
  }

  /// A value of type number that is equal to the integer.
  public static func number(_ value: some BinaryInteger) -> CtyValue {
    if let value = Int64(exactly: value) { return CtyValue(number: BigNumber.Float(value)) }
    if let value = UInt64(exactly: value) { return CtyValue(number: BigNumber.Float(value)) }
    // The description of an integer is decimal text, which number(parsing:)
    // accepts.
    return try! number(parsing: String(value))
  }

  /// A value of type number that is equal to the float.
  ///
  /// The number keeps the binary value of the float, with its 53 bits of
  /// precision. It equals the number of the shortest decimal text of the
  /// float, because cty compares numbers by that text.
  ///
  /// - Precondition: `value` is not a NaN, because cty has no NaN. Use
  ///   ``number(exactly:)-(Double)`` for a value that can be one.
  public static func number(_ value: Double) -> CtyValue {
    precondition(!value.isNaN, "cty has no NaN")
    return CtyValue(number: BigNumber.Float(value))
  }

  /// A value of type number that is equal to the float, or `nil` if it is a
  /// NaN, which cty does not have.
  public static func number(exactly value: Double) -> CtyValue? {
    value.isNaN ? nil : number(value)
  }

  /// A value of type number that is equal to the decimal.
  ///
  /// - Precondition: `value` is not a NaN, because cty has no NaN. Use
  ///   ``number(exactly:)-(Decimal)`` for a value that can be one.
  public static func number(_ value: Decimal) -> CtyValue {
    precondition(!value.isNaN, "cty has no NaN")
    // The description of a Decimal is plain decimal text, which
    // number(parsing:) accepts.
    return try! number(parsing: value.description)
  }

  /// A value of type number that is equal to the decimal, or `nil` if it is
  /// a NaN, which cty does not have.
  public static func number(exactly value: Decimal) -> CtyValue? {
    value.isNaN ? nil : number(value)
  }

  /// A value of type number from decimal text, such as `"12.5"` or
  /// `"-1e3"`.
  ///
  /// The text is an optional sign, then decimal digits with an optional
  /// radix point, then an optional exponent with `e` or `E`. `inf` and
  /// `Inf`, with an optional sign, are the infinities. A binary exponent
  /// with `p` or `P` is also accepted.
  ///
  /// The number has 512 bits of precision by default, rounded to nearest
  /// even. A
  /// decimal fraction that recurs in binary is cut to that precision.
  /// That is more than the precision of a `Double`, so `number(0.1)` and
  /// `number(parsing: "0.1")` are different binary values. They are equal
  /// in cty, because cty compares numbers by their shortest decimal text.
  /// Make numbers from text with this function only, so that the same text
  /// always gives the same number.
  ///
  /// - Parameters:
  ///   - text: The text of the number.
  ///   - precision: The number of bits of precision. Use the default for a
  ///     number from a configuration.
  /// - Throws: ``CtyError`` if the text is not a number.
  /// - Precondition: The precision is greater than zero.
  public static func number(
    parsing text: String, precision: Int = 512
  ) throws(CtyError) -> CtyValue {
    precondition(precision > 0, "the precision of a number must be greater than zero")
    do {
      return CtyValue(
        number: try BigNumber.Float.parse(text, precision: precision))
    } catch {
      throw CtyError("a number is required")
    }
  }

  init(number: BigNumber.Float) {
    self.init(type: .number, storage: .number(number))
  }

  /// A value of type number with a big float, as it is.
  package static func number(_ value: BigNumber.Float) -> CtyValue {
    CtyValue(number: value)
  }

  /// A value of type string.
  ///
  /// cty normalizes the string to Unicode Normalization Form C, so
  /// ``stringValue`` can give back other Unicode scalars than the ones you
  /// put in.
  public static func string(_ value: String) -> CtyValue {
    CtyValue(type: .string, storage: .string(normalizedString(value)))
  }
}
