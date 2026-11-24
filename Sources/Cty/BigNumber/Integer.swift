extension BigNumber {
  /// An integer of any size.
  package struct Integer: Sendable, Equatable {
    /// Whether the integer is negative. Zero is never negative.
    var isNegative: Bool
    var magnitude: BigNumber.Natural

    init(isNegative: Bool, magnitude: BigNumber.Natural) {
      self.isNegative = isNegative && !magnitude.isZero
      self.magnitude = magnitude
    }
  }
}

extension BigNumber.Integer {
  package init(_ value: Int64) {
    self.init(isNegative: value < 0, magnitude: BigNumber.Natural(value.magnitude))
  }

  package static func + (x: BigNumber.Integer, y: BigNumber.Integer) -> BigNumber.Integer {
    if x.isNegative == y.isNegative {
      return BigNumber.Integer(isNegative: x.isNegative, magnitude: x.magnitude + y.magnitude)
    }
    if x.magnitude >= y.magnitude {
      return BigNumber.Integer(isNegative: x.isNegative, magnitude: x.magnitude - y.magnitude)
    }
    return BigNumber.Integer(isNegative: y.isNegative, magnitude: y.magnitude - x.magnitude)
  }

  package static func - (x: BigNumber.Integer, y: BigNumber.Integer) -> BigNumber.Integer {
    x + BigNumber.Integer(isNegative: !y.isNegative, magnitude: y.magnitude)
  }

  /// Parses an integer in a base from 2 to 62, or returns `nil` if the
  /// text is not one.
  ///
  /// The text is an optional sign, `+` or `-`, then at least one digit.
  /// The digits are `0` to `9`, then `a` to `z`, then `A` to `Z`. For a
  /// base up to 36, the upper-case letters are the same digits as the
  /// lower-case ones. A digit must be less than the base. A prefix or
  /// underscores are not allowed for these bases.
  ///
  /// - Precondition: The base is from 2 to 62.
  package init?(_ text: String, base: Int) {
    precondition((2...62).contains(base), "invalid number base \(base)")
    var digits = Substring(text).utf8[...]
    var isNegative = false
    if let sign = digits.first, sign == UInt8(ascii: "+") || sign == UInt8(ascii: "-") {
      isNegative = sign == UInt8(ascii: "-")
      digits = digits.dropFirst()
    }
    guard !digits.isEmpty else { return nil }
    let bigBase = BigNumber.Natural(base)
    var magnitude = BigNumber.Natural()
    for char in digits {
      let digit: Int
      switch char {
      case UInt8(ascii: "0")...UInt8(ascii: "9"):
        digit = Int(char - UInt8(ascii: "0"))
      case UInt8(ascii: "a")...UInt8(ascii: "z"):
        digit = Int(char - UInt8(ascii: "a")) + 10
      case UInt8(ascii: "A")...UInt8(ascii: "Z"):
        digit = Int(char - UInt8(ascii: "A")) + (base <= 36 ? 10 : 36)
      default:
        return nil
      }
      guard digit < base else { return nil }
      magnitude = magnitude * bigBase + BigNumber.Natural(digit)
    }
    self.init(isNegative: isNegative, magnitude: magnitude)
  }
}

extension Int64 {
  /// The integer as an `Int64`, or `nil` if it is out of the range.
  init?(exactly integer: BigNumber.Integer) {
    guard integer.magnitude.bitWidth <= 64 else { return nil }
    let magnitude = integer.magnitude.uint64
    if integer.isNegative {
      guard magnitude <= Int64.min.magnitude else { return nil }
      self.init(truncatingIfNeeded: 0 &- magnitude)
    } else {
      self.init(exactly: magnitude)
    }
  }
}
