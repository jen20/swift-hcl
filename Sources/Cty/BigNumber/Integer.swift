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
