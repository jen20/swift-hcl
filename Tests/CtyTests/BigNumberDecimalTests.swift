import Testing

// Internal declaration used: BigNumber.DecimalText, because the float text
// output uses it, and no public API exposes it. The cases come from the Go
// math/big decimal tests.
@testable import Cty

@Suite struct BigNumberDecimalTests {
  static let initCases: [(UInt64, Int, String)] = [
    (0, 0, "0"),
    (0, -100, "0"),
    (0, 100, "0"),
    (1, 0, "1"),
    (1, 10, "1024"),
    (1, 100, "1267650600228229401496703205376"),
    (
      1, -100,
      "0.0000000000000000000000000000007888609052210118054117285652827862296732064351090230047702789306640625"
    ),
    (12_345_678, 8, "3160493568"),
    (12_345_678, -8, "48225.3046875"),
    (195_312, 9, "99999744"),
    (1_953_125, 9, "1000000000"),
  ]

  @Test("TestDecimalInit", arguments: initCases)
  func decimalInit(x: UInt64, shift: Int, want: String) {
    let d = BigNumber.DecimalText(BigNumber.Natural(x), shift: shift)
    #expect(d.description == want)
  }

  static let roundingCases: [(UInt64, Int, String, String, String)] = [
    (0, 0, "0", "0", "0"),
    (0, 1, "0", "0", "0"),

    (1, 0, "0", "0", "10"),
    (5, 0, "0", "0", "10"),
    (9, 0, "0", "10", "10"),

    (15, 1, "10", "20", "20"),
    (45, 1, "40", "40", "50"),
    (95, 1, "90", "100", "100"),

    (12_344_999, 4, "12340000", "12340000", "12350000"),
    (12_345_000, 4, "12340000", "12340000", "12350000"),
    (12_345_001, 4, "12340000", "12350000", "12350000"),
    (23_454_999, 4, "23450000", "23450000", "23460000"),
    (23_455_000, 4, "23450000", "23460000", "23460000"),
    (23_455_001, 4, "23450000", "23460000", "23460000"),

    (99_994_999, 4, "99990000", "99990000", "100000000"),
    (99_995_000, 4, "99990000", "100000000", "100000000"),
    (99_999_999, 4, "99990000", "100000000", "100000000"),

    (12_994_999, 4, "12990000", "12990000", "13000000"),
    (12_995_000, 4, "12990000", "13000000", "13000000"),
    (12_999_999, 4, "12990000", "13000000", "13000000"),
  ]

  @Test("TestDecimalRounding", arguments: roundingCases)
  func decimalRounding(x: UInt64, n: Int, down: String, even: String, up: String) {
    let d = BigNumber.DecimalText(BigNumber.Natural(x), shift: 0)

    var roundedDown = d
    roundedDown.roundDown(toDigits: n)
    #expect(roundedDown.description == down)

    var roundedEven = d
    roundedEven.round(toDigits: n)
    #expect(roundedEven.description == even)

    var roundedUp = d
    roundedUp.roundUp(toDigits: n)
    #expect(roundedUp.description == up)
  }
}
