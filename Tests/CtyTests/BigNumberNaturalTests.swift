import Testing

// Internal declaration used: BigNumber.Natural, because the cty number code
// uses it for the mantissa of each float, and no public API exposes it.
// The cases come from the Go math/big nat tests.
@testable import Cty

private let maxWord = UInt64.max

private func nat(_ words: UInt64...) -> BigNumber.Natural {
  BigNumber.Natural(words: words)
}

private func nat(decimal text: String) -> BigNumber.Natural {
  BigNumber.Natural(decimalDigits: text.utf8)
}

private func nat(hex text: String) -> BigNumber.Natural {
  var x = BigNumber.Natural()
  for char in text.utf8 {
    let digit: UInt8
    switch char {
    case UInt8(ascii: "0")...UInt8(ascii: "9"): digit = char - UInt8(ascii: "0")
    case UInt8(ascii: "a")...UInt8(ascii: "f"): digit = char - UInt8(ascii: "a") + 10
    default: preconditionFailure("invalid hex digit")
    }
    x.multiplyAdd(16, UInt64(digit))
  }
  return x
}

/// A pseudo-random generator with a fixed seed, so that each run of the
/// tests uses the same operands.
private struct SplitMix64: RandomNumberGenerator {
  var state: UInt64

  mutating func next() -> UInt64 {
    state &+= 0x9e37_79b9_7f4a_7c15
    var z = state
    z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
    z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
    return z ^ (z >> 31)
  }
}

/// A random integer of `n` words, with a nonzero top word, as Go rndNat1
/// makes.
private func randomNatural(_ n: Int, _ rng: inout SplitMix64) -> BigNumber.Natural {
  var words = (0..<n).map { _ in rng.next() }
  if words[n - 1] == 0 { words[n - 1] = 1 }
  return BigNumber.Natural(words: words)
}

@Suite struct BigNumberNaturalTests {
  static let cmpCases: [(BigNumber.Natural, BigNumber.Natural, Int)] = [
    (nat(), nat(), 0),
    (nat(0), nat(0), 0),
    (nat(0), nat(1), -1),
    (nat(1), nat(0), 1),
    (nat(1), nat(1), 0),
    (nat(0, maxWord), nat(1), 1),
    (nat(1), nat(0, maxWord), -1),
    (nat(1, maxWord), nat(0, maxWord), 1),
    (nat(0, maxWord), nat(1, maxWord), -1),
    (nat(16, 571956, 8794, 68), nat(837, 9146, 1, 754489), -1),
    (nat(34986, 41, 105, 1957), nat(56, 7458, 104, 1957), 1),
  ]

  @Test("TestCmp", arguments: cmpCases)
  func cmp(x: BigNumber.Natural, y: BigNumber.Natural, r: Int) {
    #expect((x < y ? -1 : (x > y ? 1 : 0)) == r)
    #expect((x == y) == (r == 0))
  }

  // Each case is z, x, y with z = x + y.
  static let sumCases: [(BigNumber.Natural, BigNumber.Natural, BigNumber.Natural)] = [
    (nat(), nat(), nat()),
    (nat(1), nat(), nat(1)),
    (nat(1_111_111_110), nat(123_456_789), nat(987_654_321)),
    (nat(0, 0, 0, 1), nat(), nat(0, 0, 0, 1)),
    (nat(0, 0, 0, 1_111_111_110), nat(0, 0, 0, 123_456_789), nat(0, 0, 0, 987_654_321)),
    (nat(0, 0, 0, 1), nat(0, 0, maxWord), nat(0, 0, 1)),
  ]

  @Test("TestAdd", arguments: sumCases)
  func add(z: BigNumber.Natural, x: BigNumber.Natural, y: BigNumber.Natural) {
    #expect(x + y == z)
    #expect(y + x == z)
  }

  @Test("TestSub", arguments: sumCases)
  func sub(z: BigNumber.Natural, x: BigNumber.Natural, y: BigNumber.Natural) {
    #expect(z - x == y)
    #expect(z - y == x)
  }

  // Each case is z, x, y with z = x × y.
  static let prodCases: [(BigNumber.Natural, BigNumber.Natural, BigNumber.Natural)] = [
    (nat(), nat(991), nat()),
    (nat(991), nat(991), nat(1)),
    (nat(991 * 991), nat(991), nat(991)),
    (nat(8, 22, 15), nat(2, 3), nat(4, 5)),
    (nat(10, 27, 52, 45, 28), nat(2, 3, 4), nat(5, 6, 7)),
    (nat(12, 32, 61, 100, 94, 76, 45), nat(2, 3, 4, 5), nat(6, 7, 8, 9)),
    (nat(14, 37, 70, 114, 170, 166, 148, 115, 66), nat(2, 3, 4, 5, 6), nat(7, 8, 9, 10, 11)),
    (nat(991 * 991, 991 * 2, 1), nat(991, 1), nat(991, 1)),
    (nat(991 * 991, 991 * 777 * 2, 777 * 777), nat(991, 777), nat(991, 777)),
    (nat(0, 0, 991 * 991), nat(0, 991), nat(0, 991)),
    (nat(1 * 991, 2 * 991, 3 * 991, 4 * 991), nat(1, 2, 3, 4), nat(991)),
    (nat(4, 11, 20, 30, 20, 11, 4), nat(1, 2, 3, 4), nat(4, 3, 2, 1)),
    // 3**100 × 3**28 = 3**128
    (
      nat(decimal: "11790184577738583171520872861412518665678211592275841109096961"),
      nat(decimal: "515377520732011331036461129765621272702107522001"),
      nat(decimal: "22876792454961")
    ),
    // z = 111...1 (20000 digits), x = 10**10000 + 1, y = 111...1 (10000 digits)
    (
      nat(decimal: String(repeating: "1", count: 20000)),
      nat(decimal: "1" + String(repeating: "0", count: 9999) + "1"),
      nat(decimal: String(repeating: "1", count: 10000))
    ),
  ]

  @Test("TestNatMul", arguments: prodCases)
  func mul(z: BigNumber.Natural, x: BigNumber.Natural, y: BigNumber.Natural) {
    #expect(x * y == z)
    #expect(y * x == z)
  }

  @Test("TestNatMulWords")
  func mulWords() {
    // Products of the words that make carries, checked by division.
    let words: [UInt64] = [0, 1, 2, 3, 4, ~0, ~1, ~2, ~3]
    var rng = SplitMix64(state: 1)
    for size in 1..<10 {
      for _ in 0..<10 {
        let x = BigNumber.Natural(words: (0..<size).map { _ in words.randomElement(using: &rng)! })
        let y = BigNumber.Natural(words: (0..<size).map { _ in words.randomElement(using: &rng)! })
        let z = x * y
        if !y.isZero {
          let (q, r) = z.quotientAndRemainder(dividingBy: y)
          #expect(q == x)
          #expect(r.isZero)
        }
      }
    }
  }

  @Test("TestShiftLeft")
  func shiftLeft() {
    #expect(nat() << 0 == nat())
    #expect(nat() << 1 == nat())
    #expect(nat(1) << 0 == nat(1))
    #expect(nat(1) << 1 == nat(2))
    #expect(nat(1 << 63) << 1 == nat(0, 1))
    #expect(nat(1 << 63, 0) << 1 == nat(0, 1))
    #expect(nat(1) << 130 == nat(0, 0, 4))
  }

  @Test("TestShiftRight")
  func shiftRight() {
    #expect(nat() >> 0 == nat())
    #expect(nat() >> 1 == nat())
    #expect(nat(1) >> 0 == nat(1))
    #expect(nat(1) >> 1 == nat())
    #expect(nat(2) >> 1 == nat(1))
    #expect(nat(0, 1) >> 1 == nat(1 << 63))
    #expect(nat(2, 1, 1) >> 1 == nat(1 << 63 + 1, 1 << 63))
    #expect(nat(0, 0, 4) >> 130 == nat(1))
  }

  @Test("TestBitLen")
  func bitLen() {
    #expect(nat().bitWidth == 0)
    #expect(nat(1).bitWidth == 1)
    #expect(nat(0, 1).bitWidth == 65)
    #expect(nat().trailingZeroBitCount == 0)
    #expect(nat(0, 8).trailingZeroBitCount == 67)
  }

  static let strCases: [(BigNumber.Natural, Int, String)] = [
    (nat(), 2, "0"),
    (nat(1), 2, "1"),
    (nat(0xc5), 2, "11000101"),
    (nat(0o3271), 8, "3271"),
    (nat(10), 10, "10"),
    (nat(1_234_567_890), 10, "1234567890"),
    (nat(0xdead_beef), 16, "deadbeef"),
    (nat(0x229be7), 17, "1a2b3c"),
    (nat(0x3096_63e6), 32, "o9cov6"),
  ]

  @Test("TestString", arguments: strCases)
  func string(x: BigNumber.Natural, base: Int, text: String) {
    #expect(x.text(base: base) == text)
  }

  @Test("TestStringUppercase")
  func stringUppercase() {
    #expect(nat(0xdead_beef).text(base: 16, uppercase: true) == "DEADBEEF")
  }

  @Test("TestStringPowers")
  func stringPowers() {
    // Each power of each base has a 1 and then zeros.
    for base in [2, 8, 10, 16, 36] {
      var x: BigNumber.Natural = 1
      for p in 0..<200 {
        #expect(x.text(base: base) == "1" + String(repeating: "0", count: p))
        x.multiplyAdd(UInt64(base), 0)
      }
    }
  }

  @Test("TestScanDecimal")
  func scanDecimal() {
    let text = "11790184577738583171520872861412518665678211592275841109096961"
    #expect(nat(decimal: text).text(base: 10) == text)
    #expect(nat(decimal: "0000").isZero)
  }

  @Test("TestNatDiv")
  func div() {
    var rng = SplitMix64(state: 2)
    let sizes = [1, 2, 5, 8, 15, 25, 40, 65, 100]
    for i in sizes {
      for j in sizes {
        let a = randomNatural(i, &rng)
        var b = randomNatural(j, &rng)
        // The test needs b >= 2.
        if b == 1 { b = 2 }
        // Choose a remainder c < b.
        var c = randomNatural(j, &rng)
        if c >= b {
          var words = c.words
          words[words.count - 1] = 0
          c = BigNumber.Natural(words: words)
        }
        let x = a * b + c
        let (q, r) = x.quotientAndRemainder(dividingBy: b)
        #expect(q == a, "wrong quotient for \(i) by \(j) words")
        #expect(r == c, "wrong remainder for \(i) by \(j) words")
      }
    }
  }

  @Test("TestIssue37499")
  func issue37499() {
    // v is slightly larger than u >> N, so the first guess of the
    // quotient is too large.
    let u = nat(
      hex:
        "2b6c385a05be027f5c22005b63c42a1165b79ff510e1706b39f8489c1d28e57bb5ba4ef9fd9387a3e344402c0a453381"
    )
    let v = nat(hex: "2b6c385a05be027f5c22005b63c42a1165b79ff510e1706c")
    let (q, _) = u.quotientAndRemainder(dividingBy: v)
    #expect(q.text(base: 16) == "fffffffffffffffffffffffffffffffffffffffffffffffb")
  }

  @Test("TestNatDivAddBack")
  func divAddBack() {
    // The guess of the first quotient digit is one too large after the
    // refinement, so the division adds the divisor back. This is the case
    // of Hacker's Delight divmnu, with 64-bit words.
    let u = nat(0, 0, 1 << 63, 1 << 63 - 1)
    let v = nat(1, 0, 1 << 63)
    let (q, r) = u.quotientAndRemainder(dividingBy: v)
    #expect(q * v + r == u)
    #expect(r < v)
  }
}
