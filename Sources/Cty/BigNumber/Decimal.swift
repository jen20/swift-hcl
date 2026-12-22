// Decimal numbers for the conversion of a float to text only. The only
// operations are the exact conversion from binary to decimal, and
// rounding.
//
// A binary fraction converts exactly to decimal, because 2 divides 10.
// So a right shift of the mantissa can happen in decimal. A left shift
// happens in binary, where it is exact too.

extension BigNumber {
  /// A decimal number: `0.digits × 10**exponent`, with the digits of the
  /// mantissa in ASCII, most significant first, and no trailing zeros.
  /// Zero has no digits and an exponent of 0.
  struct DecimalText: CustomStringConvertible {
    var digits: [UInt8] = []
    var exponent = 0

    /// The largest shift that one pass of ``shiftRight(_:)`` can do
    /// without overflow. `(1 << maxShift - 1) × 10 + 9` must fit in a
    /// 64-bit word. The digits do not depend on the size of the word.
    private static let maxShift = 64 - 4

    init() {}

    /// The exact decimal value of `value × 2**shift`.
    init(_ value: BigNumber.Natural, shift: some BinaryInteger) {
      if value.isZero { return }
      var m = value
      var shift = Int64(shift)

      // If the shift is to the right, first remove the trailing zero
      // bits of m. A shift in decimal is likely slower.
      if shift < 0 {
        let s = Swift.min(-shift, Int64(m.trailingZeroBitCount))
        m >>= Int(s)
        shift += s
      }

      // Do a left shift in binary.
      if shift > 0 {
        m <<= Int(shift)
        shift = 0
      }

      // Convert the mantissa to decimal.
      let s = Array(m.text(base: 10).utf8)
      var n = s.count
      exponent = n
      // Trim trailing zeros. The exponent tracks the decimal point
      // independently of the number of digits.
      while n > 0 && s[n - 1] == UInt8(ascii: "0") {
        n -= 1
      }
      digits = Array(s[..<n])

      // Do the rest of a right shift in decimal.
      if shift < 0 {
        while shift < -Int64(Self.maxShift) {
          shiftRight(Self.maxShift)
          shift += Int64(Self.maxShift)
        }
        shiftRight(Int(-shift))
      }
    }

    /// Sets the decimal to `self >> s`, by shift and subtract.
    ///
    /// - Precondition: `s` is not more than ``maxShift``.
    private mutating func shiftRight(_ s: Int) {
      let zero = UInt64(UInt8(ascii: "0"))

      // Pick up enough leading digits to cover the first shift.
      var r = 0  // read index
      var n: UInt64 = 0
      while n >> s == 0 && r < digits.count {
        let ch = UInt64(digits[r])
        r += 1
        n = n * 10 + ch - zero
      }
      if n == 0 {
        // The decimal is zero. This does not happen, but handle it.
        digits.removeAll()
        return
      }
      while n >> s == 0 {
        r += 1
        n *= 10
      }
      exponent += 1 - r

      // Read a digit, write a digit.
      var w = 0  // write index
      let mask = UInt64(1) << s - 1
      while r < digits.count {
        let ch = UInt64(digits[r])
        r += 1
        let d = n >> s
        n &= mask  // n -= d << s
        digits[w] = UInt8(d + zero)
        w += 1
        n = n * 10 + ch - zero
      }

      // Write the extra digits that still fit.
      while n > 0 && w < digits.count {
        let d = n >> s
        n &= mask
        digits[w] = UInt8(d + zero)
        w += 1
        n *= 10
      }
      digits.removeSubrange(w...)  // the number can be shorter, as 1024 >> 10 is

      // Append the digits that did not fit.
      while n > 0 {
        let d = n >> s
        n &= mask
        digits.append(UInt8(d + zero))
        n *= 10
      }

      trim()
    }

    /// The decimal in plain notation, such as `0.00123`, `12.3` or
    /// `12300`.
    var description: String {
      if digits.isEmpty { return "0" }
      var buf: [UInt8] = []
      if exponent <= 0 {
        // 0.00ddd
        buf += "0.".utf8
        buf += repeatElement(UInt8(ascii: "0"), count: -exponent)
        buf += digits
      } else if exponent < digits.count {
        // dd.ddd
        buf += digits[..<exponent]
        buf.append(UInt8(ascii: "."))
        buf += digits[exponent...]
      } else {
        // ddd00
        buf += digits
        buf += repeatElement(UInt8(ascii: "0"), count: exponent - digits.count)
      }
      return String(decoding: buf, as: UTF8.self)
    }

    /// The digit at index `i`, or `0` past the end.
    func digit(at i: Int) -> UInt8 {
      0 <= i && i < digits.count ? digits[i] : UInt8(ascii: "0")
    }

    /// Whether to round up to `n` digits: round half to even.
    private func shouldRoundUp(toDigits n: Int) -> Bool {
      if digits[n] == UInt8(ascii: "5") && n + 1 == digits.count {
        // exactly halfway - round to even
        return n > 0 && (digits[n - 1] - UInt8(ascii: "0")) & 1 != 0
      }
      // not halfway - digit tells all (there are no trailing zeros)
      return digits[n] >= UInt8(ascii: "5")
    }

    /// Rounds to at most `n` digits, half to even. A negative `n` leaves
    /// the decimal as it is.
    mutating func round(toDigits n: Int) {
      if n < 0 || n >= digits.count { return }
      if shouldRoundUp(toDigits: n) {
        roundUp(toDigits: n)
      } else {
        roundDown(toDigits: n)
      }
    }

    mutating func roundUp(toDigits n: Int) {
      if n < 0 || n >= digits.count { return }
      var n = n
      // find first digit < '9'
      while n > 0 && digits[n - 1] >= UInt8(ascii: "9") {
        n -= 1
      }
      if n == 0 {
        // all digits are '9's => round up to '1' and update exponent
        digits = [UInt8(ascii: "1")]
        exponent += 1
        return
      }
      digits[n - 1] += 1
      digits.removeSubrange(n...)
    }

    mutating func roundDown(toDigits n: Int) {
      if n < 0 || n >= digits.count { return }
      digits.removeSubrange(n...)
      trim()
    }

    /// Removes trailing zeros. They have no meaning for the value.
    private mutating func trim() {
      while let last = digits.last, last == UInt8(ascii: "0") {
        digits.removeLast()
      }
      if digits.isEmpty { exponent = 0 }
    }
  }
}
