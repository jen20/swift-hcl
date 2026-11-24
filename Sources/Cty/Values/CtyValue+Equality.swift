extension CtyValue: Equatable {
  /// Whether the two values have the same type and the same value.
  ///
  /// This is raw equality: two unknown values of the same type are equal,
  /// and two null values of the same type are equal. It does not follow
  /// the short-circuit rules of the cty equality operation for unknown
  /// values and the dynamic type. It suits tests better than real
  /// use.
  public static func == (lhs: CtyValue, rhs: CtyValue) -> Bool {
    guard lhs.type == rhs.type else { return false }
    switch (lhs.storage, rhs.storage) {
    case (.null, .null), (.unknown, .unknown): return true
    case (.bool(let x), .bool(let y)): return x == y
    case (.number(let x, _), .number(let y, _)): return rawNumberEqual(x, y)
    case (.string(let x), .string(let y)): return x == y
    default: return false
    }
  }
}

extension CtyValue {
  /// A form of the text of a number.
  public enum NumberFormat: Sendable, Hashable {
    /// Digits without an exponent, such as `1234.5`.
    case decimal

    /// Digits with an exponent, such as `1.2345e+03`.
    case scientific

    /// The form with an exponent if the exponent is less than -4 or not less
    /// than the number of digits, and else the form without one.
    case general
  }
}
