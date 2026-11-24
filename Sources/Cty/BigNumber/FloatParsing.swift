extension BigNumber {
  /// The error of ``Float/parse(_:precision:)``.
  struct ParseError: Error {
    let message: String
  }
}

extension BigNumber.Float {
  /// Parses a decimal number, and rounds it to the precision.
  ///
  /// The text is `[sign] (float | "inf" | "Inf")`, and a float is a
  /// mantissa of decimal digits with an optional radix point, then an
  /// optional exponent: `e` or `E` for a decimal exponent, `p` or `P` for
  /// a binary exponent. Only base 10 is supported.
  static func parse(
    _ text: String, precision: Int
  ) throws(BigNumber.ParseError) -> BigNumber.Float {
    var reader = ByteReader(bytes: Array(text.utf8))
    let isNegative = scanSign(&reader)

    let rest = reader.bytes[reader.index...]
    if rest.elementsEqual("Inf".utf8) || rest.elementsEqual("inf".utf8) {
      return .infinity(isNegative: isNegative)
    }

    let (digits, pointOffset) = try scanMantissa(&reader)
    let (exponent, exponentBase) = try scanExponent(&reader)
    if let extra = reader.next() {
      throw BigNumber.ParseError(
        message: "expected end of string, found \(Character(Unicode.Scalar(extra)))")
    }
    if digits.isZero {
      return BigNumber.Float(isNegative: isNegative, magnitude: 0, precision: precision)
    }

    // The value is digits × 10**pointOffset × exponentBase**exponent.
    // Split each power of ten into powers of two and five, in Int64
    // arithmetic that wraps.
    let powerOfTwo = Int64(digits.bitWidth) &+ Int64(pointOffset) &+ exponent
    let powerOfFive = Int64(pointOffset) &+ (exponentBase == 10 ? exponent : 0)

    guard let powerOfTwo = Int(exactly: powerOfTwo), exponentRange.contains(powerOfTwo) else {
      throw BigNumber.ParseError(message: "exponent overflow")
    }
    // This float keeps all the digits, so that only the last step rounds.
    let float = BigNumber.Float(
      isNegative: isNegative, mantissa: digits, exponent: powerOfTwo, precision: precision)
    if powerOfFive == 0 {
      return float.rounded(toPrecision: precision)
    }
    // Use 64 more bits for the power of five.
    let factor = self.powerOfFive(powerOfFive.magnitude, precision: precision + 64)
    return powerOfFive < 0
      ? float.divided(by: factor, precision: precision)
      : float.multiplied(by: factor, precision: precision)
  }

  /// 5**n, rounded to the precision.
  private static func powerOfFive(_ n: UInt64, precision: Int) -> BigNumber.Float {
    func float(_ value: UInt64, precision: Int) -> BigNumber.Float {
      BigNumber.Float(
        isNegative: false, magnitude: BigNumber.Natural(value), precision: precision)
    }
    // 5**27 is the largest power of five that fits in a UInt64.
    let direct = Swift.min(n, 27)
    var result = float((0..<direct).reduce(1) { power, _ in power * 5 }, precision: precision)

    // Square the factor for each bit of the rest. It has 64 more bits than
    // the result.
    var rest = n - direct
    var factor = float(5, precision: precision + 64)
    while rest > 0 {
      if rest & 1 != 0 {
        result = result.multiplied(by: factor, precision: precision)
      }
      factor = factor.multiplied(by: factor)
      rest >>= 1
    }
    return result
  }
}

/// A reader of bytes that can step back one byte.
private struct ByteReader {
  let bytes: [UInt8]
  var index = 0

  mutating func next() -> UInt8? {
    guard index < bytes.count else { return nil }
    defer { index += 1 }
    return bytes[index]
  }

  mutating func unread() {
    index -= 1
  }
}

private func scanSign(_ r: inout ByteReader) -> Bool {
  guard let ch = r.next() else { return false }
  switch ch {
  case UInt8(ascii: "-"): return true
  case UInt8(ascii: "+"): return false
  default:
    r.unread()
    return false
  }
}

/// Scans decimal digits with an optional radix point. Returns the digits
/// as an integer, and the negated number of digits after the radix point.
private func scanMantissa(_ r: inout ByteReader) throws(BigNumber.ParseError) -> (
  BigNumber.Natural, Int
) {
  var digits: [UInt8] = []
  var pointIndex: Int?
  while let ch = r.next() {
    if ch == UInt8(ascii: ".") && pointIndex == nil {
      pointIndex = digits.count
    } else if ch.isASCIIDigit {
      digits.append(ch)
    } else {
      r.unread()
      break
    }
  }
  if digits.isEmpty {
    throw BigNumber.ParseError(message: "number has no digits")
  }
  let value = BigNumber.Natural(decimalDigits: digits)
  return (value, pointIndex.map { $0 - digits.count } ?? 0)
}

/// Scans an optional exponent. Returns the exponent and its base: 10 for
/// `e` or `E`, 2 for `p` or `P`.
private func scanExponent(_ r: inout ByteReader) throws(BigNumber.ParseError) -> (Int64, Int) {
  guard let ch = r.next() else { return (0, 10) }
  let base: Int
  switch ch {
  case UInt8(ascii: "e"), UInt8(ascii: "E"): base = 10
  case UInt8(ascii: "p"), UInt8(ascii: "P"): base = 2
  default:
    r.unread()
    return (0, 10)
  }

  var text = ""
  var next = r.next()
  if let sign = next, sign == UInt8(ascii: "+") || sign == UInt8(ascii: "-") {
    if sign == UInt8(ascii: "-") { text = "-" }
    next = r.next()
  }
  var hasDigits = false
  while let ch = next {
    guard ch.isASCIIDigit else {
      r.unread()
      break
    }
    text.append(Character(Unicode.Scalar(ch)))
    hasDigits = true
    next = r.next()
  }
  guard hasDigits else {
    throw BigNumber.ParseError(message: "number has no digits")
  }
  // The exponent must fit in an Int64.
  guard let exp = Int64(text) else {
    throw BigNumber.ParseError(message: "exponent out of range")
  }
  return (exp, base)
}
