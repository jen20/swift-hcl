// A cty number is a binary floating-point number with a precision and
// rounding rules of its own. The Swift standard library has no such float
// type, so this file implements the float operations that cty uses, on top
// of BigNumber.Natural.

/// The arbitrary-precision arithmetic that cty numbers use.
///
/// ``Float`` is the number itself. ``Natural`` is the unsigned integer under
/// it, ``Integer`` is a signed integer, and ``DecimalText`` is a decimal
/// number for the conversion to text.
package enum BigNumber {}

extension BigNumber {
  /// How a rounded result relates to the exact result.
  package enum Accuracy: Sendable {
    case below
    case exact
    case above
  }

  /// An arbitrary-precision binary floating-point number, with the
  /// precision and rounding rules of go-cty numbers.
  ///
  /// Each operation computes the exact result, and then rounds it to the
  /// precision of the result: to the nearest float, or to the one with an
  /// even mantissa if two are equally near. If the caller gives no
  /// precision, the result has the larger precision of the operands.
  package struct Float: Sendable {
    /// What kind of number the float is.
    enum Kind: Sendable {
      case zero
      case finite
      case infinite
    }

    /// The range of the exponent of a finite float. A result above the
    /// range is an infinity, and a result below it is zero.
    static let exponentRange = Int64(Int32.min)...Int64(Int32.max)

    /// The precision in bits. An infinity can have a precision of 0, so
    /// that it does not change the precision of a result.
    package let precision: Int
    let kind: Kind
    /// Whether the float has a minus sign. Zero can have one too.
    let isNegative: Bool
    /// The significant bits of a finite float, at most ``precision`` of
    /// them. There can be zero bits at the end.
    let mantissa: BigNumber.Natural
    /// The exponent of a finite float, whose magnitude is
    /// `0.mantissa × 2**exponent`.
    ///
    /// It has 64 bits on each platform, because the sum of two exponents
    /// does not fit in 32 bits.
    let exponent: Int64

    /// A float without a mantissa: a zero or an infinity.
    private init(_ kind: Kind, isNegative: Bool, precision: Int) {
      self.precision = precision
      self.kind = kind
      self.isNegative = isNegative
      mantissa = 0
      exponent = 0
    }

    /// Rounds `±magnitude × 2**scale` to the precision.
    ///
    /// - Parameter hasLowerBits: Whether the exact value is a bit larger
    ///   than the magnitude, because bits below it are already gone. Then
    ///   the magnitude must have more bits than the precision.
    init(
      isNegative: Bool, magnitude: BigNumber.Natural, scale: Int64 = 0, precision: Int,
      hasLowerBits: Bool = false
    ) {
      var mantissa = magnitude
      var exponent = Int64(magnitude.bitWidth) + scale
      let extraBits = magnitude.bitWidth - precision

      if magnitude.isZero || exponent < Self.exponentRange.lowerBound {
        self.init(.zero, isNegative: isNegative, precision: precision)
        return
      }
      if extraBits > 0 && exponent <= Self.exponentRange.upperBound {
        // The exact value is more than half way to the next float if the
        // highest extra bit is set, and any bit below it.
        let isHalfOrMore = (magnitude >> (extraBits - 1)) & 1 != 0
        let isExactlyHalf = !hasLowerBits && magnitude.trailingZeroBitCount == extraBits - 1
        mantissa >>= extraBits
        if isHalfOrMore && (!isExactlyHalf || mantissa & 1 != 0) {
          mantissa += 1
          if mantissa.bitWidth > precision {
            // The mantissa is now a power of two.
            mantissa >>= 1
            exponent += 1
          }
        }
      }
      if exponent > Self.exponentRange.upperBound {
        self.init(.infinite, isNegative: isNegative, precision: precision)
        return
      }
      self.init(
        isNegative: isNegative, mantissa: mantissa, exponent: exponent, precision: precision)
    }

    /// A finite float with exactly these parts.
    init(isNegative: Bool, mantissa: BigNumber.Natural, exponent: Int64, precision: Int) {
      self.precision = precision
      kind = .finite
      self.isNegative = isNegative
      self.mantissa = mantissa
      self.exponent = exponent
    }

    /// The infinity with the given sign.
    static func infinity(isNegative: Bool) -> BigNumber.Float {
      BigNumber.Float(.infinite, isNegative: isNegative, precision: 0)
    }
  }
}

extension BigNumber.Float {
  /// A float with 64 bits of precision.
  init(_ value: UInt64) {
    self.init(isNegative: false, magnitude: BigNumber.Natural(value), precision: 64)
  }

  /// A float with 64 bits of precision.
  init(_ value: Int64) {
    self.init(isNegative: value < 0, magnitude: BigNumber.Natural(value.magnitude), precision: 64)
  }

  /// A float with the precision of a `Double`.
  ///
  /// - Precondition: The value is not a NaN.
  package init(_ value: Double) {
    precondition(!value.isNaN, "a BigNumber cannot be NaN")
    let isNegative = value.sign == .minus
    let precision = Double.significandBitCount + 1
    if value.isInfinite {
      self.init(.infinite, isNegative: isNegative, precision: precision)
      return
    }
    var magnitude = BigNumber.Natural(value.significandBitPattern)
    var scale = Int64(Double.leastNormalMagnitude.exponent) - Int64(Double.significandBitCount)
    if value.isNormal {
      magnitude |= BigNumber.Natural(1) << Double.significandBitCount
      scale = Int64(value.exponent) - Int64(Double.significandBitCount)
    }
    self.init(isNegative: isNegative, magnitude: magnitude, scale: scale, precision: precision)
  }

  /// A float with the value of an integer, rounded to the precision.
  ///
  /// Without a precision, the float has the precision of the bit length of
  /// the integer, and at least 64.
  package init(_ integer: BigNumber.Integer, precision: Int? = nil) {
    self.init(
      isNegative: integer.isNegative, magnitude: integer.magnitude,
      precision: precision ?? Swift.max(integer.magnitude.bitWidth, 64))
  }
}

extension BigNumber.Float {
  /// -1, 0 or 1, as the float is less than, equal to or greater than zero.
  package var sign: Int {
    kind == .zero ? 0 : (isNegative ? -1 : 1)
  }

  package var isInfinite: Bool { kind == .infinite }

  /// The smallest precision that can represent the float without loss.
  var minimumPrecision: Int {
    kind == .finite ? mantissa.bitWidth - mantissa.trailingZeroBitCount : 0
  }

  /// Whether the float is a whole number. An infinity is not one.
  package var isInteger: Bool {
    switch kind {
    case .zero: true
    case .finite: exponent > 0 && minimumPrecision <= exponent
    case .infinite: false
    }
  }

  /// The power of two that the mantissa, read as an integer, is scaled by.
  var scale: Int64 { exponent - Int64(mantissa.bitWidth) }

  /// The float truncated toward zero to an integer, or `nil` for an
  /// infinity.
  package var integer: BigNumber.Integer? {
    switch kind {
    case .zero: BigNumber.Integer(0)
    case .infinite: nil
    case .finite:
      // A float below 1 can have a very large negative scale.
      exponent <= 0
        ? BigNumber.Integer(0)
        : BigNumber.Integer(
          isNegative: isNegative,
          magnitude: scale >= 0 ? mantissa << Int(scale) : mantissa >> Int(-scale))
    }
  }

  /// The accuracy of ``integer``: `.below` if the integer is less than the
  /// float, and `.above` if it is greater.
  package var integerAccuracy: BigNumber.Accuracy {
    isInteger ? .exact : truncationAccuracy
  }

  /// The accuracy of a value that is nearer to zero than the float.
  private var truncationAccuracy: BigNumber.Accuracy { isNegative ? .above : .below }

  /// The float truncated toward zero to an `Int64`. A float out of the range
  /// gives the nearest end of the range.
  var int64: (value: Int64, accuracy: BigNumber.Accuracy) {
    // A large exponent makes an integer of many bits, so look at it first.
    if exponent <= Int64.bitWidth, let integer, let value = Int64(exactly: integer) {
      return (value, integerAccuracy)
    }
    return isNegative ? (.min, .above) : (.max, .below)
  }

  /// The nearest `Double`. A float out of the range gives an infinity.
  package var double: (value: Double, accuracy: BigNumber.Accuracy) {
    switch kind {
    case .zero: return (isNegative ? -0.0 : 0.0, .exact)
    case .infinite: return (isNegative ? -.infinity : .infinity, .exact)
    case .finite: break
    }

    // A Double has fewer bits if it is less than the smallest normal one.
    // The leading bit of the float is worth 2**(exponent - 1).
    let missingBits = Swift.max(0, Int64(Double.leastNormalMagnitude.exponent) - (exponent - 1))
    let bits = Int64(Double.significandBitCount) + 1 - missingBits
    let magnitude: Double
    let isAbove: Bool
    if bits <= 0 {
      // The float is less than the smallest Double. It rounds up if it is
      // more than half of that.
      isAbove = bits == 0 && minimumPrecision > 1
      magnitude = isAbove ? .leastNonzeroMagnitude : 0
    } else {
      let rounded = rounded(toPrecision: Int(bits))
      isAbove = rounded.magnitude > self.magnitude
      if rounded.isInfinite || rounded.exponent - 1 > Int(Double.greatestFiniteMagnitude.exponent) {
        return isNegative ? (-.infinity, .below) : (.infinity, .above)
      }
      if minimumPrecision <= bits {
        return (Double(exactly: rounded, isNegative: isNegative), .exact)
      }
      magnitude = Double(exactly: rounded, isNegative: false)
    }
    return isNegative
      ? (-magnitude, isAbove ? .below : .above)
      : (magnitude, isAbove ? .above : .below)
  }
}

extension Double {
  /// The magnitude of a finite float that a `Double` represents exactly,
  /// with the given sign.
  fileprivate init(exactly float: BigNumber.Float, isNegative: Bool) {
    // Scale the mantissa to the range from 1 to 2 first. Then only the last
    // step can make a subnormal number, and it is exact.
    let significand =
      Double(float.mantissa.uint64)
      / Double(sign: .plus, exponent: float.mantissa.bitWidth - 1, significand: 1)
    self.init(
      sign: isNegative ? .minus : .plus, exponent: Int(float.exponent - 1), significand: significand
    )
  }
}

extension BigNumber.Float {
  /// The float rounded to the precision.
  func rounded(toPrecision precision: Int) -> BigNumber.Float {
    guard kind == .finite else {
      return BigNumber.Float(kind, isNegative: isNegative, precision: precision)
    }
    return BigNumber.Float(
      isNegative: isNegative, magnitude: mantissa, scale: scale, precision: precision)
  }

  /// The float with the given sign, and the same magnitude and precision.
  private func with(isNegative: Bool) -> BigNumber.Float {
    guard kind == .finite else {
      return BigNumber.Float(kind, isNegative: isNegative, precision: precision)
    }
    return BigNumber.Float(
      isNegative: isNegative, mantissa: mantissa, exponent: exponent, precision: precision)
  }

  /// The float with its sign flipped, with the same precision.
  var negated: BigNumber.Float { with(isNegative: !isNegative) }

  /// The absolute value of the float, with the same precision.
  var magnitude: BigNumber.Float { with(isNegative: false) }

  /// The product of two floats.
  ///
  /// - Precondition: The operands are not zero and an infinity.
  func multiplied(by other: BigNumber.Float, precision: Int? = nil) -> BigNumber.Float {
    let precision = precision ?? Swift.max(self.precision, other.precision)
    let isNegative = isNegative != other.isNegative
    switch (kind, other.kind) {
    case (.finite, .finite):
      return BigNumber.Float(
        isNegative: isNegative, magnitude: mantissa * other.mantissa, scale: scale + other.scale,
        precision: precision)
    case (.zero, .infinite), (.infinite, .zero):
      preconditionFailure("multiplication of zero with infinity")
    case (.infinite, _), (_, .infinite):
      return BigNumber.Float(.infinite, isNegative: isNegative, precision: precision)
    case (.zero, _), (_, .zero):
      return BigNumber.Float(.zero, isNegative: isNegative, precision: precision)
    }
  }

  /// The quotient of two floats. The quotient of a finite float and zero is
  /// an infinity.
  ///
  /// - Precondition: The operands are not both zero or both infinities.
  func divided(by other: BigNumber.Float, precision: Int? = nil) -> BigNumber.Float {
    let precision = precision ?? Swift.max(self.precision, other.precision)
    let isNegative = isNegative != other.isNegative
    switch (kind, other.kind) {
    case (.finite, .finite):
      // Shift the dividend so that the quotient has at least two more bits
      // than the precision. Then the quotient, and whether there is a
      // remainder, give the correctly rounded result.
      let shift = Swift.max(0, precision + 2 + other.mantissa.bitWidth - mantissa.bitWidth)
      let (quotient, remainder) = (mantissa << shift)
        .quotientAndRemainder(dividingBy: other.mantissa)
      return BigNumber.Float(
        isNegative: isNegative, magnitude: quotient, scale: scale - other.scale - Int64(shift),
        precision: precision, hasLowerBits: !remainder.isZero)
    case (.zero, .zero), (.infinite, .infinite):
      preconditionFailure("division of zero by zero or infinity by infinity")
    case (.zero, _), (_, .infinite):
      return BigNumber.Float(.zero, isNegative: isNegative, precision: precision)
    case (.infinite, _), (_, .zero):
      return BigNumber.Float(.infinite, isNegative: isNegative, precision: precision)
    }
  }

  /// The sum of two floats.
  ///
  /// - Precondition: The operands are not infinities with opposite signs.
  func adding(_ other: BigNumber.Float, precision: Int? = nil) -> BigNumber.Float {
    let precision = precision ?? Swift.max(self.precision, other.precision)
    switch (kind, other.kind) {
    case (.finite, .finite):
      // Shift the mantissas so that their lowest bits are worth the same.
      let scale = Swift.min(self.scale, other.scale)
      let sum =
        BigNumber.Integer(isNegative: isNegative, magnitude: mantissa << Int(self.scale - scale))
        + BigNumber.Integer(
          isNegative: other.isNegative, magnitude: other.mantissa << Int(other.scale - scale))
      return BigNumber.Float(
        isNegative: sum.isNegative, magnitude: sum.magnitude, scale: scale, precision: precision)
    case (.infinite, .infinite):
      precondition(
        isNegative == other.isNegative, "addition of infinities with opposite signs")
      return rounded(toPrecision: precision)
    case (.zero, .zero):
      // Only the sum of two negative zeros is a negative zero.
      return BigNumber.Float(
        .zero, isNegative: isNegative && other.isNegative, precision: precision)
    case (.infinite, _), (_, .zero):
      return rounded(toPrecision: precision)
    case (_, .infinite), (.zero, _):
      return other.rounded(toPrecision: precision)
    }
  }

  /// The difference of two floats.
  ///
  /// - Precondition: The operands are not infinities with equal signs.
  func subtracting(_ other: BigNumber.Float, precision: Int? = nil) -> BigNumber.Float {
    adding(other.negated, precision: precision)
  }
}

/// The order of the numeric values. The precision has no effect, and
/// negative zero equals zero.
extension BigNumber.Float: Comparable {
  package static func == (x: BigNumber.Float, y: BigNumber.Float) -> Bool {
    !(x < y) && !(y < x)
  }

  package static func < (x: BigNumber.Float, y: BigNumber.Float) -> Bool {
    if x.sign != y.sign { return x.sign < y.sign }
    return switch x.sign {
    case 0: false
    case 1: isMagnitudeLess(x, than: y)
    default: isMagnitudeLess(y, than: x)
    }
  }

  /// Compares the magnitudes of two floats that are not zero.
  private static func isMagnitudeLess(_ x: BigNumber.Float, than y: BigNumber.Float) -> Bool {
    if x.isInfinite || y.isInfinite { return !x.isInfinite }
    if x.exponent != y.exponent { return x.exponent < y.exponent }
    // The exponents are equal, so compare the mantissas as fractions: align
    // them to the same number of bits.
    let width = Swift.max(x.mantissa.bitWidth, y.mantissa.bitWidth)
    return x.mantissa << (width - x.mantissa.bitWidth) < y.mantissa << (width - y.mantissa.bitWidth)
  }
}
