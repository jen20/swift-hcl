// Tests of the primitive constructors. The expected texts are those that
// go-cty v1.19.0 gives for the same input. go-cty parses a number to 512
// bits, rounds to the nearest even, and prints the fewest digits that give
// the same number.

import Cty
import Foundation
import Testing

@Suite struct NumberTests {
  static let zeros300 = String(repeating: "0", count: 299)

  static let parseCases: [(String, String)] = [
    ("0", "0"),
    ("-0", "-0"),
    ("1", "1"),
    ("-1", "-1"),
    ("0.1", "0.1"),
    ("12.5", "12.5"),
    ("-12.5", "-12.5"),
    ("1e3", "1000"),
    ("1E-3", "0.001"),
    ("1.5e+10", "15000000000"),
    (".5", "0.5"),
    ("5.", "5"),
    ("1p3", "8"),
    ("1e-300", "0.\(zeros300)1"),
    ("1e300", "1\(zeros300)0"),
    ("123456789012345678901234567890", "123456789012345678901234567890"),
    ("0.1000000000000000055511151231257827", "0.1000000000000000055511151231257827"),
    (
      "3.14159265358979323846264338327950288419716939937510582097494459",
      "3.14159265358979323846264338327950288419716939937510582097494459"
    ),
    ("9223372036854775808", "9223372036854775808"),
    ("-9223372036854775809", "-9223372036854775809"),
    ("1e-1000", "0.\(String(repeating: "0", count: 999))1"),
    ("1e1000", "1\(String(repeating: "0", count: 1000))"),
    ("2.5e-400", "0.\(String(repeating: "0", count: 399))25"),
    ("0.000001", "0.000001"),
    ("Inf", "+Inf"),
    ("-inf", "-Inf"),
    ("+Inf", "+Inf"),
  ]

  @Test(arguments: parseCases)
  func parsesDecimalText(text: String, want: String) throws {
    let value = try CtyValue.number(parsing: text)
    #expect(value.type == .number)
    #expect(value.decimalString == want)
  }

  @Test(arguments: [
    "", "a", "1e", ".", "1..2", "--1", "1_000", "0x10", " 1", "1e99999999999999999999",
  ])
  func rejectsTextThatIsNotANumber(text: String) {
    #expect(throws: CtyError("a number is required")) {
      try CtyValue.number(parsing: text)
    }
  }

  static let doubleCases: [(Double, String)] = [
    (0, "0"),
    (-0.0, "-0"),
    (0.1, "0.1"),
    (0.3, "0.3"),
    (1.0 / 3, "0.3333333333333333"),
    (1e100, "1" + String(repeating: "0", count: 100)),
    (.leastNonzeroMagnitude, "0." + String(repeating: "0", count: 323) + "4940656458412465"),
    (2.2250738585072014e-308, "0." + String(repeating: "0", count: 307) + "22250738585072014"),
    (.greatestFiniteMagnitude, "17976931348623157" + String(repeating: "0", count: 292)),
    (123.456, "123.456"),
    (-2.5, "-2.5"),
    (.infinity, "+Inf"),
  ]

  @Test(arguments: doubleCases)
  func makesANumberFromADouble(value: Double, want: String) {
    #expect(CtyValue.number(value).decimalString == want)
  }

  @Test func makesNumbersFromIntegers() {
    #expect(CtyValue.number(42).decimalString == "42")
    #expect(CtyValue.number(Int64.min).decimalString == "-9223372036854775808")
    #expect(CtyValue.number(UInt64.max).decimalString == "18446744073709551615")
  }

  @Test func makesANumberFromADecimal() throws {
    #expect(CtyValue.number(Decimal(string: "12.25")!) == (try CtyValue.number(parsing: "12.25")))
    #expect(CtyValue.number(Decimal(string: "-0.1")!).decimalString == "-0.1")
    #expect(
      CtyValue.number(Decimal(string: "1e30")!).decimalString == "1"
        + String(repeating: "0", count: 30))
  }

  @Test func theConstantsAreNumbers() {
    #expect(CtyValue.zero.decimalString == "0")
    #expect(CtyValue.positiveInfinity.decimalString == "+Inf")
    #expect(CtyValue.negativeInfinity.decimalString == "-Inf")
  }

  // Raw equality compares integers exactly, and other numbers by their
  // shortest decimal text (cty.rawNumberEqual).
  @Test func equalNumbers() throws {
    #expect(CtyValue.number(0.1) == (try CtyValue.number(parsing: "0.1")))
    #expect(CtyValue.number(-0.0) == CtyValue.zero)
    #expect(CtyValue.number(5) == CtyValue.number(5.0))
    #expect(CtyValue.number(5) == (try CtyValue.number(parsing: "5.000")))
    #expect(CtyValue.positiveInfinity == (try CtyValue.number(parsing: "+Inf")))
    #expect(
      CtyValue.number(0.1) != (try CtyValue.number(parsing: "0.1000000000000000055511151231257827"))
    )
    #expect(CtyValue.number(1) != CtyValue.number(-1))
    #expect(CtyValue.positiveInfinity != CtyValue.negativeInfinity)
    #expect(try CtyValue.number(parsing: "9223372036854775808") != CtyValue.number(Int64.max))
  }

  // A read gives nil for a number that does not fit the type exactly.
  @Test(
    arguments: [
      ("0", 0), ("-12", -12), ("1e3", 1000), ("9223372036854775807", Int.max),
      ("-9223372036854775808", Int.min), ("0.5", nil), ("-12.5", nil),
      ("9223372036854775808", nil), ("-9223372036854775809", nil), ("1e1000", nil),
      ("Inf", nil), ("-Inf", nil),
    ] as [(String, Int?)])
  func readsAnInt(text: String, want: Int?) throws {
    #expect(try CtyValue.number(parsing: text).intValue == want)
  }

  @Test(
    arguments: [
      ("0", 0), ("-0", -0.0), ("0.1", 0.1), ("12.5", 12.5), ("1e-300", 1e-300),
      ("Inf", .infinity),
      ("-Inf", -.infinity),
      // The nearest Double has the text "0.1".
      ("0.10000000000000001", nil),
      ("0.1000000000000000055511151231257827", nil),
      // The nearest Double is the smallest denormal, 4.9406564584124654e-324.
      ("2.5e-324", nil),
      ("1e400", nil), ("1e-400", nil),
      // cty compares whole numbers exactly, and the nearest Double is a
      // different whole number.
      ("1.7976931348623157e308", nil), ("1e300", nil),
      ("123456789012345678901234567890", nil),
    ] as [(String, Double?)])
  func readsADouble(text: String, want: Double?) throws {
    let got = try CtyValue.number(parsing: text).doubleValue
    #expect(got == want)
    #expect(got?.sign == want?.sign)
  }

  @Test func readsTheDoubleOfAnyDouble() {
    for double in [0.1, 1.0 / 3, .leastNonzeroMagnitude, .greatestFiniteMagnitude, -123.456] {
      #expect(CtyValue.number(double).doubleValue == double)
    }
  }

  @Test(
    arguments: [
      ("0", "0"), ("0.1", "0.1"), ("-12.5", "-12.5"),
      ("123456789012345678901234567890", "123456789012345678901234567890"),
      ("1e30", "1000000000000000000000000000000"),
      // A Decimal has a 128-bit mantissa, so these 39 digits are too many.
      ("9.87654321098765432109876543210987654321", nil),
      ("1e-1000", nil), ("Inf", nil),
    ] as [(String, String?)])
  func readsADecimal(text: String, want: String?) throws {
    let got = try CtyValue.number(parsing: text).decimalValue
    #expect(got == want.map { Decimal(string: $0)! })
  }

  // The expected texts are those that go-cty gives with the same format
  // and precision.
  @Test(
    arguments: [
      (CtyValue.number(5), "5", "5.000e+00", "5.00"),
      (.number(1_234_567_890_123), "1.23456789e+12", "1.235e+12", "1234567890123.00"),
      (.number(1.0 / 3), "0.3333333333", "3.333e-01", "0.33"),
      (.number(12.5), "12.5", "1.250e+01", "12.50"),
      (.number(0.000012345), "1.2345e-05", "1.234e-05", "0.00"),
    ])
  func formatsNumberText(value: CtyValue, g10: String, e3: String, f2: String) {
    #expect(value.numberText(.general, digits: 10) == g10)
    #expect(value.numberText(.scientific, digits: 3) == e3)
    #expect(value.numberText(.decimal, digits: 2) == f2)
  }
}
