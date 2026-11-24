extension BigNumber {
  /// An unsigned integer of any size.
  ///
  /// The words are little-endian: `words[0]` is the least significant word.
  /// The most significant word is never 0, so zero has no words. The word
  /// is `UInt64` on every platform, so the results do not depend on the
  /// size of `UInt`.
  struct Natural: Sendable, Equatable {
    private(set) var words: [UInt64]

    /// Makes an integer from little-endian words that can have leading
    /// zeros.
    init(words: [UInt64]) {
      self.words = words
      normalize()
    }

    init() {
      words = []
    }

    /// - Precondition: The value is not negative and fits in a `UInt64`.
    init<T: BinaryInteger>(_ value: T) {
      self.init(words: [UInt64(value)])
    }

    /// Makes an integer from ASCII decimal digits.
    ///
    /// - Precondition: Each byte is a digit from `0` to `9`.
    init(decimalDigits digits: some Collection<UInt8>) {
      self.init()
      // 10**19 is the largest power of ten that fits in a UInt64.
      var chunk: UInt64 = 0
      var scale: UInt64 = 1
      for digit in digits {
        precondition(
          digit.isASCIIDigit, "invalid decimal digit")
        chunk = chunk * 10 + UInt64(digit - UInt8(ascii: "0"))
        scale *= 10
        if scale == 10_000_000_000_000_000_000 {
          multiplyAdd(scale, chunk)
          chunk = 0
          scale = 1
        }
      }
      if scale > 1 {
        multiplyAdd(scale, chunk)
      }
    }

    private mutating func normalize() {
      while let last = words.last, last == 0 {
        words.removeLast()
      }
    }
  }
}

extension BigNumber.Natural: ExpressibleByIntegerLiteral {
  init(integerLiteral value: UInt64) {
    self.init(value)
  }
}

extension BigNumber.Natural {
  var isZero: Bool { words.isEmpty }

  /// The number of bits up to and including the most significant 1 bit.
  /// Zero has a bit width of 0.
  var bitWidth: Int {
    guard let last = words.last else { return 0 }
    return words.count * 64 - last.leadingZeroBitCount
  }

  /// The number of 0 bits below the least significant 1 bit. Zero has 0.
  var trailingZeroBitCount: Int {
    for (i, word) in words.enumerated() where word != 0 {
      return i * 64 + word.trailingZeroBitCount
    }
    return 0
  }

  /// The value as a `UInt64`.
  ///
  /// - Precondition: The value fits in a `UInt64`.
  var uint64: UInt64 {
    precondition(words.count <= 1, "BigNumber.Natural does not fit in a UInt64")
    return words.first ?? 0
  }

  /// Sets the integer to `self × m + a`.
  mutating func multiplyAdd(_ m: UInt64, _ a: UInt64) {
    var carry = a
    for i in words.indices {
      let (hi, lo) = words[i].multipliedFullWidth(by: m)
      let (sum, overflow) = lo.addingReportingOverflow(carry)
      words[i] = sum
      carry = hi &+ (overflow ? 1 : 0)
    }
    if carry != 0 {
      words.append(carry)
    }
    normalize()
  }
}

extension BigNumber.Natural: Comparable {
  static func < (x: BigNumber.Natural, y: BigNumber.Natural) -> Bool {
    if x.words.count != y.words.count {
      return x.words.count < y.words.count
    }
    for i in x.words.indices.reversed() where x.words[i] != y.words[i] {
      return x.words[i] < y.words[i]
    }
    return false
  }
}

extension BigNumber.Natural {
  static func + (x: BigNumber.Natural, y: BigNumber.Natural) -> BigNumber.Natural {
    let (long, short) = x.words.count >= y.words.count ? (x, y) : (y, x)
    var words = long.words
    var carry = false
    for i in words.indices {
      let addend = i < short.words.count ? short.words[i] : 0
      if !carry && i >= short.words.count { break }
      let (s1, o1) = words[i].addingReportingOverflow(addend)
      let (s2, o2) = s1.addingReportingOverflow(carry ? 1 : 0)
      words[i] = s2
      carry = o1 || o2
    }
    if carry {
      words.append(1)
    }
    return BigNumber.Natural(words: words)
  }

  /// - Precondition: `x` is not less than `y`.
  static func - (x: BigNumber.Natural, y: BigNumber.Natural) -> BigNumber.Natural {
    precondition(x >= y, "BigNumber.Natural subtraction underflow")
    var words = x.words
    var borrow = false
    for i in words.indices {
      if !borrow && i >= y.words.count { break }
      let subtrahend = i < y.words.count ? y.words[i] : 0
      let (d1, o1) = words[i].subtractingReportingOverflow(subtrahend)
      let (d2, o2) = d1.subtractingReportingOverflow(borrow ? 1 : 0)
      words[i] = d2
      borrow = o1 || o2
    }
    return BigNumber.Natural(words: words)
  }

  static func * (x: BigNumber.Natural, y: BigNumber.Natural) -> BigNumber.Natural {
    if x.isZero || y.isZero { return BigNumber.Natural() }
    var words = [UInt64](repeating: 0, count: x.words.count + y.words.count)
    for (i, xi) in x.words.enumerated() {
      var carry: UInt64 = 0
      for (j, yj) in y.words.enumerated() {
        let (hi, lo) = xi.multipliedFullWidth(by: yj)
        let (s1, o1) = lo.addingReportingOverflow(words[i + j])
        let (s2, o2) = s1.addingReportingOverflow(carry)
        words[i + j] = s2
        // hi ≤ 2**64 - 2, so adding the two carries cannot overflow.
        carry = hi &+ (o1 ? 1 : 0) &+ (o2 ? 1 : 0)
      }
      words[i + y.words.count] = carry
    }
    return BigNumber.Natural(words: words)
  }

  /// `x` shifted left by `n` bits. A negative `n` shifts right.
  static func << (x: BigNumber.Natural, n: Int) -> BigNumber.Natural {
    if n < 0 { return x >> -n }
    if x.isZero || n == 0 { return x }
    let wordShift = n / 64
    let bitShift = n % 64
    var words = [UInt64](repeating: 0, count: wordShift)
    words.reserveCapacity(wordShift + x.words.count + 1)
    if bitShift == 0 {
      words += x.words
    } else {
      var carry: UInt64 = 0
      for word in x.words {
        words.append(word << bitShift | carry)
        carry = word >> (64 - bitShift)
      }
      words.append(carry)
    }
    return BigNumber.Natural(words: words)
  }

  /// `x` shifted right by `n` bits. A negative `n` shifts left.
  static func >> (x: BigNumber.Natural, n: Int) -> BigNumber.Natural {
    if n < 0 { return x << -n }
    let wordShift = n / 64
    let bitShift = n % 64
    guard wordShift < x.words.count else { return BigNumber.Natural() }
    if bitShift == 0 {
      return BigNumber.Natural(words: Array(x.words[wordShift...]))
    }
    var words: [UInt64] = []
    words.reserveCapacity(x.words.count - wordShift)
    for i in wordShift..<x.words.count {
      let high = i + 1 < x.words.count ? x.words[i + 1] << (64 - bitShift) : 0
      words.append(x.words[i] >> bitShift | high)
    }
    return BigNumber.Natural(words: words)
  }

  static func & (x: BigNumber.Natural, y: BigNumber.Natural) -> BigNumber.Natural {
    BigNumber.Natural(words: zip(x.words, y.words).map { $0 & $1 })
  }

  static func | (x: BigNumber.Natural, y: BigNumber.Natural) -> BigNumber.Natural {
    let (long, short) = x.words.count >= y.words.count ? (x, y) : (y, x)
    var words = long.words
    for (i, word) in short.words.enumerated() {
      words[i] |= word
    }
    return BigNumber.Natural(words: words)
  }

  static func += (x: inout BigNumber.Natural, y: BigNumber.Natural) { x = x + y }
  static func -= (x: inout BigNumber.Natural, y: BigNumber.Natural) { x = x - y }
  static func *= (x: inout BigNumber.Natural, y: BigNumber.Natural) { x = x * y }
  static func <<= (x: inout BigNumber.Natural, n: Int) { x = x << n }
  static func >>= (x: inout BigNumber.Natural, n: Int) { x = x >> n }
  static func |= (x: inout BigNumber.Natural, y: BigNumber.Natural) { x = x | y }
}

extension BigNumber.Natural {
  /// The quotient and remainder of `self / divisor`.
  ///
  /// - Precondition: The divisor is not zero.
  func quotientAndRemainder(
    dividingBy divisor: BigNumber.Natural
  ) -> (quotient: BigNumber.Natural, remainder: BigNumber.Natural) {
    precondition(!divisor.isZero, "division by zero")
    if self < divisor {
      return (BigNumber.Natural(), self)
    }
    if divisor.words.count == 1 {
      let (q, r) = quotientAndRemainder(dividingBy: divisor.words[0])
      return (q, BigNumber.Natural(r))
    }
    return divideLong(by: divisor)
  }

  /// The quotient and remainder of `self / divisor`, for a divisor of one
  /// word.
  ///
  /// - Precondition: The divisor is not zero.
  func quotientAndRemainder(
    dividingBy divisor: UInt64
  ) -> (quotient: BigNumber.Natural, remainder: UInt64) {
    precondition(divisor != 0, "division by zero")
    var quotient = [UInt64](repeating: 0, count: words.count)
    var remainder: UInt64 = 0
    for i in words.indices.reversed() {
      (quotient[i], remainder) = divisor.dividingFullWidth((remainder, words[i]))
    }
    return (BigNumber.Natural(words: quotient), remainder)
  }

  /// Long division for a divisor of at least two words that is not
  /// greater than `self`.
  ///
  /// This is algorithm D of Knuth, TAOCP volume 2, section 4.3.1.
  private func divideLong(
    by divisor: BigNumber.Natural
  ) -> (quotient: BigNumber.Natural, remainder: BigNumber.Natural) {
    let n = divisor.words.count
    let m = words.count - n

    // Scale the operands so that the top bit of the divisor is 1. Then each
    // guess of a quotient digit is at most 2 too large.
    let shift = divisor.words[n - 1].leadingZeroBitCount
    let v = (divisor << shift).words
    var u = (self << shift).words
    u += repeatElement(0, count: words.count + 1 - u.count)

    var q = [UInt64](repeating: 0, count: m + 1)
    let vn1 = v[n - 1]
    let vn2 = v[n - 2]

    for j in stride(from: m, through: 0, by: -1) {
      // Guess the quotient digit from the top two words of the current
      // section of u. u[j+n] ≤ vn1, or the digit would be more than one
      // word. For u[j+n] == vn1, the guess is the largest word.
      var qhat = UInt64.max
      if u[j + n] != vn1 {
        var rhat: UInt64
        (qhat, rhat) = vn1.dividingFullWidth((u[j + n], u[j + n - 1]))

        // Refine the guess with the next word of each operand.
        var (x1, x2) = qhat.multipliedFullWidth(by: vn2)
        let ujn2 = u[j + n - 2]
        while x1 > rhat || x1 == rhat && x2 > ujn2 {
          qhat -= 1
          let (sum, overflow) = rhat.addingReportingOverflow(vn1)
          rhat = sum
          // If rhat overflows, rhat:u[j+n-2] is now greater than x1:x2.
          if overflow { break }
          if vn2 > x2 { x1 -= 1 }
          x2 &-= vn2
        }
      }

      // Subtract qhat × v from the current section of u.
      var carry: UInt64 = 0
      var borrow = false
      for i in 0..<n {
        let (hi, lo) = qhat.multipliedFullWidth(by: v[i])
        let (product, o1) = lo.addingReportingOverflow(carry)
        carry = hi &+ (o1 ? 1 : 0)
        let (d1, b1) = u[j + i].subtractingReportingOverflow(product)
        let (d2, b2) = d1.subtractingReportingOverflow(borrow ? 1 : 0)
        u[j + i] = d2
        borrow = b1 || b2
      }
      let (d1, b1) = u[j + n].subtractingReportingOverflow(carry)
      let (d2, b2) = d1.subtractingReportingOverflow(borrow ? 1 : 0)
      u[j + n] = d2

      // If the subtraction underflows, qhat × v is greater than u. Add v
      // back and decrement qhat. The final carry cancels the underflow.
      if b1 || b2 {
        var carry = false
        for i in 0..<n {
          let (s1, o1) = u[j + i].addingReportingOverflow(v[i])
          let (s2, o2) = s1.addingReportingOverflow(carry ? 1 : 0)
          u[j + i] = s2
          carry = o1 || o2
        }
        u[j + n] &+= carry ? 1 : 0
        qhat -= 1
      }

      q[j] = qhat
    }

    let remainder = BigNumber.Natural(words: u) >> shift
    return (BigNumber.Natural(words: q), remainder)
  }
}

extension BigNumber.Natural {
  /// The integer as text in a base from 2 to 36, with no prefix. The
  /// digits after `9` are the letters `a` to `z`, or `A` to `Z` if
  /// `uppercase` is true. Zero is `0`.
  ///
  /// - Precondition: The base is from 2 to 36.
  func text(base: Int, uppercase: Bool = false) -> String {
    precondition((2...36).contains(base), "invalid number base \(base)")
    if isZero { return "0" }

    // Divide by the largest power of the base that fits in a word, and
    // write each remainder as a chunk of digits.
    let b = UInt64(base)
    var chunkDigits = 1
    var chunkBase = b
    while true {
      let (next, overflow) = chunkBase.multipliedReportingOverflow(by: b)
      if overflow { break }
      chunkBase = next
      chunkDigits += 1
    }

    let letters = uppercase ? UInt8(ascii: "A") : UInt8(ascii: "a")
    var digits: [UInt8] = []  // least significant first
    var x = self
    while !x.isZero {
      var r: UInt64
      (x, r) = x.quotientAndRemainder(dividingBy: chunkBase)
      for _ in 0..<chunkDigits {
        if x.isZero && r == 0 { break }
        let d = UInt8(r % b)
        digits.append(d < 10 ? UInt8(ascii: "0") + d : letters + d - 10)
        r /= b
      }
    }
    return String(decoding: digits.reversed(), as: UTF8.self)
  }
}
