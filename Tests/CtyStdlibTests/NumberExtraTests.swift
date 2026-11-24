// Tests of the number functions: the errors, and results checked against
// go-cty.

import Cty
import CtyStdlib
import TestSupport
import Testing

private func number(_ text: String) -> CtyValue {
  try! CtyValue.number(parsing: text)
}

/// The message of an error.
private func message(_ call: () throws -> CtyValue) -> String? {
  do {
    _ = try call()
    return nil
  } catch {
    return errorText(error)
  }
}

@Test func undefinedArithmeticOnInfinitiesFails() {
  #expect(
    message { try CtyFunction.add(.positiveInfinity, .negativeInfinity) }
      == "can't compute sum of opposing infinities")
  #expect(
    message { try CtyFunction.subtract(.negativeInfinity, .negativeInfinity) }
      == "can't subtract infinity from itself")
  #expect(
    message { try CtyFunction.multiply(.number(0), .positiveInfinity) }
      == "can't multiply zero by infinity")
  #expect(
    message { try CtyFunction.divide(.number(0), .number(0)) }
      == "can't divide zero by zero or infinity by infinity")
  #expect(
    message { try CtyFunction.divide(.negativeInfinity, .positiveInfinity) }
      == "can't divide zero by zero or infinity by infinity")
  #expect(
    message { try CtyFunction.modulo(.positiveInfinity, .number(0)) }
      == "can't use modulo with zero and infinity")
  #expect(
    message { try CtyFunction.modulo(.number(0), .negativeInfinity) }
      == "can't use modulo with zero and infinity")
}

@Test func moduloOfInfinitiesThatAreNotTheCtyValues() throws {
  // Only .positiveInfinity and .negativeInfinity themselves count as an
  // infinity in the check for zero and an infinity. Another infinity
  // divided by a finite number makes go-cty panic, and throws here.
  // Other results of Go 1.27.
  let infinity = CtyValue.number(Double.infinity)
  let infiniteDividend = "can't use modulo with an infinite dividend and a finite divisor"
  #expect(message { try CtyFunction.modulo(infinity, .number(2)) } == infiniteDividend)
  #expect(
    message { try CtyFunction.modulo(.number(-Double.infinity), .number(2)) } == infiniteDividend)
  let zeroAndInfinity = "can't use modulo with zero and infinity"
  #expect(message { try CtyFunction.modulo(.number(2), infinity) } == zeroAndInfinity)
  #expect(message { try CtyFunction.modulo(.number(0), infinity) } == zeroAndInfinity)
  #expect(message { try CtyFunction.modulo(infinity, infinity) } == zeroAndInfinity)
  #expect(try CtyFunction.modulo(infinity, .number(0)) == .positiveInfinity)
  #expect(try CtyFunction.modulo(.positiveInfinity, .number(2)) == .positiveInfinity)
  #expect(try CtyFunction.modulo(.number(2), .positiveInfinity) == .positiveInfinity)
  #expect(try CtyFunction.modulo(infinity, .positiveInfinity) == .positiveInfinity)
  #expect(message { try CtyFunction.modulo(.number(0), .positiveInfinity) } == zeroAndInfinity)
}

@Test func definedArithmeticOnInfinitiesWorks() throws {
  #expect(try CtyFunction.add(.positiveInfinity, .positiveInfinity) == .positiveInfinity)
  #expect(try CtyFunction.subtract(.positiveInfinity, .negativeInfinity) == .positiveInfinity)
  #expect(try CtyFunction.multiply(.number(-2), .positiveInfinity) == .negativeInfinity)
  #expect(try CtyFunction.divide(.positiveInfinity, .number(0)) == .positiveInfinity)
}

@Test func arithmeticKeepsTheMarksOfTheOperands() throws {
  let mark = CtyMark("sensitive")
  #expect(
    try CtyFunction.add(CtyValue.number(1).marked(mark), .number(2))
      == CtyValue.number(3).marked(mark))
}

@Test func minAndMaxWithoutNumbersFail() {
  #expect(message { try CtyFunction.min() } == "must pass at least one number")
  #expect(message { try CtyFunction.max() } == "must pass at least one number")
}

@Test func intTruncatesALargeNumber() throws {
  #expect(
    try CtyFunction.int(number("-999999999999999999999999999999999999999999999999999999999999.7"))
      == number("-999999999999999999999999999999999999999999999999999999999999"))
  #expect(try CtyFunction.int(.number(-0.5)) == .number(0))
}

@Test func intOfAnInfinityFails() {
  // go-cty gives this error when the function is called directly, and
  // panics when it is called through its function value. Both fail with
  // this error here.
  #expect(
    message { try CtyFunction.int(.positiveInfinity) } == "can't truncate infinity to an integer")
  #expect(
    message { try CtyFunction.int(.number(-Double.infinity)) }
      == "can't truncate infinity to an integer")
}

@Test func ceilAndFloorOfFractionsNearZero() throws {
  #expect(try CtyFunction.ceil(.number(-0.5)) == .number(0))
  #expect(try CtyFunction.ceil(.number(0.5)) == .number(1))
  #expect(try CtyFunction.floor(.number(-0.5)) == .number(-1))
  #expect(try CtyFunction.floor(.number(0.5)) == .number(0))
  #expect(try CtyFunction.floor(.number(7)) == .number(7))
}

/// Results of Go math.Pow and math.Log, from Go 1.27. The C library gives
/// other values for some of them, such as 2.5937424601000023 for 1.1^10.
@Test(
  arguments: [
    (1.1, 10.0, 2.593742460100002),
    (3, 40, 1.2157665459056929e+19),
    (1.0001, 12345, 3.436447654031931),
    (2.5, 0.3, 1.3163822043342375),
    (10, 0.5, 3.1622776601683795),
    (7, -3, 0.0029154518950437317),
    (0.9, 1000, 1.7478712517227353e-46),
    (2, 0.3, 1.2311444133449163),
    // The compiler rejects a subnormal literal on Linux, so the text is
    // read at run time.
    (Double("1e-310")!, 1.5, 0),
    (2, -1074, .leastNonzeroMagnitude),
    (-2, 3, -8),
  ])
func powMatchesTheReference(_ num: Double, _ power: Double, _ want: Double) throws {
  #expect(try CtyFunction.pow(.number(num), .number(power)).doubleValue == want)
}

@Test(
  arguments: [
    (2.0, 0.6931471805599453),
    (3, 1.0986122886681096),
    (10, 2.302585092994046),
    (0.1, -2.3025850929940455),
    (1e300, 690.7755278982137),
    (12345.678, 9.421061321291832),
  ])
func logMatchesTheReference(_ num: Double, _ want: Double) throws {
  // log(num) / log(e) is log(num), because Go math.Log(e) is 1.
  let e = 2.718281828459045
  #expect(try CtyFunction.log(.number(num), .number(e)).doubleValue == want)
}

@Test func logAndPowWithANaNResultFail() {
  let want = "the result is not a number"
  #expect(message { try CtyFunction.log(.number(-1), .number(10)) } == want)
  #expect(message { try CtyFunction.log(.number(1), .number(1)) } == want)
  #expect(message { try CtyFunction.pow(.number(-8), .number(1.5)) } == want)
}

@Test func logAndPowOfANumberOutOfTheRangeOfDoubleFail() throws {
  let max = CtyValue.number(Double.greatestFiniteMagnitude).numberText(.decimal, digits: 6)
  #expect(
    message { try CtyFunction.pow(number("1e400"), .number(2)) }
      == "value must be between -\(max) and \(max) inclusive")
  #expect(
    message { try CtyFunction.log(.number(10), number("-1e400")) }
      == "value must be between -\(max) and \(max) inclusive")
  // A number that is in the range is rounded.
  #expect(try CtyFunction.pow(number("0.1000000000000000000001"), .number(1)) == .number(0.1))
  #expect(try CtyFunction.pow(.positiveInfinity, .number(1)) == .positiveInfinity)
}

@Test func signumOfANumberThatIsNotAWholeNumberFails() {
  // signum reads the number into an `Int`.
  #expect(
    message { try CtyFunction.signum(.number(0.5)) }
      == "value must be a whole number, between \(Int.min) and \(Int.max)")
}

@Test func parseIntErrors() {
  #expect(
    message { try CtyFunction.parseInt(.number(2), .number(10)) }
      == "first argument must be a string, not number")
  #expect(
    message { try CtyFunction.parseInt(.string("1"), .number(63)) }
      == "base must be a whole number between 2 and 62 inclusive")
  #expect(
    message { try CtyFunction.parseInt(.string("1"), .number(2.5)) }
      == "value must be a whole number, between \(Int.min) and \(Int.max)")
  #expect(
    message { try CtyFunction.parseInt(.string("FF\n"), .number(10)) }
      == #"cannot parse "FF\n" as a base 10 integer"#)
  for text in ["", "-", "+", "1_000", "0x10", " 1", "1 "] {
    #expect(throws: CtyFunction.ArgumentError.self) {
      try CtyFunction.parseInt(.string(text), .number(16))
    }
  }
}

@Test func parseIntErrorsNameTheArgument() throws {
  do {
    _ = try CtyFunction.parseInt(.string("1"), .number(1))
    Issue.record("succeeded; want error")
  } catch let error as CtyFunction.ArgumentError {
    #expect(error.index == 1)
  }
  do {
    _ = try CtyFunction.parseInt(.string("z"), .number(10))
    Issue.record("succeeded; want error")
  } catch let error as CtyFunction.ArgumentError {
    #expect(error.index == 0)
  }
}

@Test func parseIntDigits() throws {
  #expect(try CtyFunction.parseInt(.string("+7"), .number(8)) == .number(7))
  #expect(try CtyFunction.parseInt(.string("-0"), .number(10)) == .number(0))
  #expect(try CtyFunction.parseInt(.string("zZ"), .number(36)) == .number(35 * 36 + 35))
  #expect(try CtyFunction.parseInt(.string("Z"), .number(62)) == .number(61))
  #expect(
    try CtyFunction.parseInt(.string("-ffffffffffffffffffffffff"), .number(16))
      == number("-79228162514264337593543950335"))
}
