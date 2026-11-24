// A list, a map and a set need elements of one type, which a literal cannot
// make sure of without a trap, so an array literal has no meaning here.

extension CtyValue: ExpressibleByStringInterpolation {
  /// A value of type string.
  public init(stringLiteral value: String) {
    self = .string(value)
  }
}

extension CtyValue: ExpressibleByIntegerLiteral {
  /// A value of type number.
  public init(integerLiteral value: Int) {
    self = .number(value)
  }
}

extension CtyValue: ExpressibleByFloatLiteral {
  /// A value of type number.
  public init(floatLiteral value: Double) {
    self = .number(value)
  }
}

extension CtyValue: ExpressibleByBooleanLiteral {
  /// A value of type bool.
  public init(booleanLiteral value: Bool) {
    self = .bool(value)
  }
}

extension CtyValue: ExpressibleByDictionaryLiteral {
  /// A value of an object type, with an attribute for each key.
  ///
  /// - Precondition: No two keys are equal.
  public init(dictionaryLiteral elements: (String, CtyValue)...) {
    self = .object(Dictionary(uniqueKeysWithValues: elements))
  }
}
