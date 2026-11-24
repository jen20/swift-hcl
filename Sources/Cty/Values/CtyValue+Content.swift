import Foundation

extension CtyValue {
  /// The content of a known, non-null value of the given type, or a stop.
  private func primitive(_ type: CtyType, _ notType: String) -> Storage {
    assertUnmarked()
    precondition(self.type == type, notType)
    precondition(!isNull, "value is null")
    precondition(isKnown, "value is unknown")
    return storage
  }

  /// The string of a value of type string, in Unicode Normalization Form
  /// C.
  ///
  /// - Precondition: The value is a known, non-null, unmarked string.
  public var stringValue: String {
    guard case .string(let string) = primitive(.string, "not a string") else {
      preconditionFailure("not a string")
    }
    return string
  }

  /// The Swift value of a value of type bool.
  ///
  /// - Precondition: The value is a known, non-null, unmarked bool.
  public var boolValue: Bool {
    guard case .bool(let bool) = primitive(.bool, "not bool") else {
      preconditionFailure("not bool")
    }
    return bool
  }

  /// The number of a known, non-null value of type number.
  var numberStorage: BigNumber.Float {
    guard case .number(let number, _) = primitive(.number, "not a number") else {
      preconditionFailure("not a number")
    }
    return number
  }

  /// The big float of a number. It is a copy.
  ///
  /// - Precondition: The value is a known, non-null, unmarked number.
  package var bigFloatValue: BigNumber.Float { numberStorage }

  /// The number as an `Int`, or `nil` if it is not a whole number in the
  /// range of `Int`.
  ///
  /// - Precondition: The value is a known, non-null, unmarked number.
  public var intValue: Int? {
    let (value, accuracy) = numberStorage.int64
    guard accuracy == .exact else { return nil }
    return Int(exactly: value)
  }

  /// The number as a `Double`, or `nil` if no `Double` is equal to it.
  ///
  /// A `Double` is equal to the number if ``number(_:)-(Double)`` gives a
  /// value that is equal to this one by `==`, which compares numbers by
  /// their shortest decimal text. So the number of `"0.1"` reads as `0.1`,
  /// but the number of `"0.10000000000000001"` reads as `nil`, because the
  /// nearest `Double` has the text `"0.1"`. The infinities read as the
  /// `Double` infinities.
  ///
  /// - Precondition: The value is a known, non-null, unmarked number.
  public var doubleValue: Double? {
    let number = numberStorage
    let (value, accuracy) = number.double
    if accuracy == .exact { return value }
    if value.isInfinite { return nil }
    return rawNumberEqual(BigNumber.Float(value), number) ? value : nil
  }

  /// The number as a `Decimal`, or `nil` if no `Decimal` is equal to it.
  ///
  /// A `Decimal` is equal to the number if ``number(_:)-(Decimal)`` gives a
  /// value that is equal to this one by `==`, which compares numbers by
  /// their shortest decimal text. A `Decimal` has at most 38 digits, and
  /// has no infinities.
  ///
  /// - Precondition: The value is a known, non-null, unmarked number.
  public var decimalValue: Decimal? {
    let number = numberStorage
    guard !number.isInfinite else { return nil }
    guard let decimal = Decimal(string: decimalString, locale: Locale(identifier: "en_US_POSIX")),
      !decimal.isNaN
    else { return nil }
    return CtyValue.number(decimal) == self ? decimal : nil
  }

  /// The number as decimal text: the shortest text that gives the same
  /// number, without an exponent, such as `"12.5"`.
  ///
  /// It is the text of the number in the cty JSON encoding. The
  /// infinities are `"+Inf"` and `"-Inf"`, and
  /// ``number(parsing:precision:)`` accepts them.
  ///
  /// - Precondition: The value is a known, non-null, unmarked number.
  public var decimalString: String {
    numberStorage.text(format: "f")
  }

  /// The number as text.
  ///
  /// - Parameters:
  ///   - format: The form of the text.
  ///   - digits: The number of digits after the point, or for
  ///     ``NumberFormat/general`` the number of significant digits. `nil`
  ///     gives the fewest digits that identify the number.
  /// - Precondition: The value is a known, non-null, unmarked number, and
  ///   `digits` is not negative.
  public func numberText(_ format: NumberFormat, digits: Int? = nil) -> String {
    precondition(digits.map { $0 >= 0 } ?? true, "the number of digits is negative")
    let verb: Character =
      switch format {
      case .decimal: "f"
      case .scientific: "e"
      case .general: "g"
      }
    return numberStorage.text(format: verb, precision: digits)
  }

  /// The number as an `Int64`, or `nil` if it is not exactly one.
  ///
  /// CtyMessagePack picks the encoding of a number by the
  /// accuracy of these reads.
  package var exactInt64Value: Int64? {
    let (value, accuracy) = numberStorage.int64
    return accuracy == .exact ? value : nil
  }

  /// The number as a `Double`, or `nil` if it is not exactly one or is a
  /// whole number.
  package var exactFractionalDoubleValue: Double? {
    let number = numberStorage
    let (value, accuracy) = number.double
    return accuracy == .exact && !number.isInteger ? value : nil
  }

  /// The value that a capsule value encapsulates, as
  /// `capsule(_:_:)` got it.
  ///
  /// cty treats values as immutable, so treat the encapsulated value as
  /// immutable too.
  ///
  /// - Precondition: The value is a known, non-null, unmarked capsule
  ///   value.
  public var encapsulatedValue: any Sendable {
    assertUnmarked()
    precondition(type.isCapsuleType, "not a capsule-typed value")
    guard case .capsule(let box) = storage else {
      preconditionFailure(isNull ? "value is null" : "value is unknown")
    }
    return box.value
  }
}
