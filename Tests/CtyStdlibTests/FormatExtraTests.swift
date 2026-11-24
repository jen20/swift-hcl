// Tests of format and formatlist. The wanted results come from Go 1.27
// with go-cty v1.19.0, apart from some error messages.

import Cty
import CtyStdlib
import TestSupport
import Testing

/// The result of a call: the string, or the error message.
enum ReferenceResult: Sendable, Equatable {
  case ok(String)
  case error(String)
}

/// A format call and its result in go-cty.
struct ReferenceFormatCase: Sendable, CustomTestStringConvertible {
  let format: String
  let args: [CtyValue]
  let want: ReferenceResult

  init(_ format: String, _ args: [CtyValue], _ want: ReferenceResult) {
    self.format = format
    self.args = args
    self.want = want
  }

  var testDescription: String {
    "\(format) \(args.map(\.debugDescription).joined(separator: " "))"
  }
}

/// The result of a call that gives a string.
func referenceResult(_ call: () throws -> CtyValue) -> ReferenceResult {
  do {
    return .ok(try call().stringValue)
  } catch {
    return .error(errorText(error))
  }
}

private func number(_ text: String) -> CtyValue {
  // The tests parse only valid numbers.
  try! CtyValue.number(parsing: text)
}

@Test(
  "format gives the results of go-cty",
  arguments: try [
    ReferenceFormatCase(
      "100%", [number("1")], .error("invalid format string starting at offset 4")),
    ReferenceFormatCase("%", [number("1")], .error("invalid format string starting at offset 1")),
    ReferenceFormatCase("%5", [number("1")], .error("invalid format string starting at offset 2")),
    ReferenceFormatCase("%[1", [number("1")], .error("invalid format string starting at offset 3")),
    ReferenceFormatCase("%.", [number("1")], .error("invalid format string starting at offset 2")),
    ReferenceFormatCase("%-", [number("1")], .error("invalid format string starting at offset 2")),
    ReferenceFormatCase(
      "abc%[", [number("1")], .error("invalid format string starting at offset 5")),
    ReferenceFormatCase(
      "%[1]", [number("1")], .error("invalid format string starting at offset 4")),
    ReferenceFormatCase(
      "%1.2.3d", [number("1")], .error("unrecognized format character '.' at offset 4")),
    ReferenceFormatCase(
      "%[1]5d", [number("1")], .error("unrecognized format character '5' at offset 4")),
    ReferenceFormatCase("%5[1]d", [number("1")], .ok("    1")),
    ReferenceFormatCase("%.[1]d", [number("1")], .ok("1")),
    ReferenceFormatCase("%05d", [number("42")], .ok("00042")),
    ReferenceFormatCase("%05d", [number("-255")], .ok("-0255")),
    ReferenceFormatCase("%05d", [number("0")], .ok("00000")),
    ReferenceFormatCase("%-05d", [number("42")], .ok("42   ")),
    ReferenceFormatCase("%-05d", [number("-255")], .ok("-255 ")),
    ReferenceFormatCase("%-05d", [number("0")], .ok("0    ")),
    ReferenceFormatCase("%+05d", [number("42")], .ok("+0042")),
    ReferenceFormatCase("%+05d", [number("-255")], .ok("-0255")),
    ReferenceFormatCase("%+05d", [number("0")], .ok("+0000")),
    ReferenceFormatCase("%x", [number("42")], .ok("2a")),
    ReferenceFormatCase("%x", [number("-255")], .ok("-ff")),
    ReferenceFormatCase("%x", [number("0")], .ok("0")),
    ReferenceFormatCase("%#x", [number("42")], .ok("0x2a")),
    ReferenceFormatCase("%#x", [number("-255")], .ok("-0xff")),
    ReferenceFormatCase("%#x", [number("0")], .ok("0x0")),
    ReferenceFormatCase("%#X", [number("42")], .ok("0X2A")),
    ReferenceFormatCase("%#X", [number("-255")], .ok("-0XFF")),
    ReferenceFormatCase("%#X", [number("0")], .ok("0X0")),
    ReferenceFormatCase("%#o", [number("42")], .ok("052")),
    ReferenceFormatCase("%#o", [number("-255")], .ok("-0377")),
    ReferenceFormatCase("%#o", [number("0")], .ok("00")),
    ReferenceFormatCase("%#b", [number("42")], .ok("0b101010")),
    ReferenceFormatCase("%#b", [number("-255")], .ok("-0b11111111")),
    ReferenceFormatCase("%#b", [number("0")], .ok("0b0")),
    ReferenceFormatCase("%.5d", [number("42")], .ok("00042")),
    ReferenceFormatCase("%.5d", [number("-255")], .ok("-00255")),
    ReferenceFormatCase("%.5d", [number("0")], .ok("00000")),
    ReferenceFormatCase("%8.5d", [number("42")], .ok("   00042")),
    ReferenceFormatCase("%8.5d", [number("-255")], .ok("  -00255")),
    ReferenceFormatCase("%8.5d", [number("0")], .ok("   00000")),
    ReferenceFormatCase("%-8.5d", [number("42")], .ok("00042   ")),
    ReferenceFormatCase("%-8.5d", [number("-255")], .ok("-00255  ")),
    ReferenceFormatCase("%-8.5d", [number("0")], .ok("00000   ")),
    ReferenceFormatCase("%08.3d", [number("42")], .ok("     042")),
    ReferenceFormatCase("%08.3d", [number("-255")], .ok("    -255")),
    ReferenceFormatCase("%08.3d", [number("0")], .ok("     000")),
    ReferenceFormatCase("% d", [number("42")], .ok(" 42")),
    ReferenceFormatCase("% d", [number("-255")], .ok("-255")),
    ReferenceFormatCase("% d", [number("0")], .ok(" 0")),
    ReferenceFormatCase("%+ d", [number("42")], .ok("+42")),
    ReferenceFormatCase("%+ d", [number("-255")], .ok("-255")),
    ReferenceFormatCase("%+ d", [number("0")], .ok("+0")),
    ReferenceFormatCase("% +d", [number("42")], .ok("+42")),
    ReferenceFormatCase("% +d", [number("-255")], .ok("-255")),
    ReferenceFormatCase("% +d", [number("0")], .ok("+0")),
    ReferenceFormatCase("%0-8d", [number("42")], .ok("42      ")),
    ReferenceFormatCase("%0-8d", [number("-255")], .ok("-255    ")),
    ReferenceFormatCase("%0-8d", [number("0")], .ok("0       ")),
    ReferenceFormatCase("%.0d", [number("42")], .ok("42")),
    ReferenceFormatCase("%.0d", [number("-255")], .ok("-255")),
    ReferenceFormatCase("%.0d", [number("0")], .ok("")),
    ReferenceFormatCase("%.d", [number("42")], .ok("42")),
    ReferenceFormatCase("%.d", [number("-255")], .ok("-255")),
    ReferenceFormatCase("%.d", [number("0")], .ok("")),
    ReferenceFormatCase("%100000000d", [number("42")], .ok("%!(NOVERB)%!(EXTRA *big.Int=42)")),
    ReferenceFormatCase("%100000000d", [number("-255")], .ok("%!(NOVERB)%!(EXTRA *big.Int=-255)")),
    ReferenceFormatCase("%100000000d", [number("0")], .ok("%!(NOVERB)%!(EXTRA *big.Int=0)")),
    ReferenceFormatCase(
      "%X", [number("1.267650600228229401496703205376e+30")], .ok("10000000000000000000000000")),
    ReferenceFormatCase(
      "%d", [number("1.5")], .error("unsupported value for \"%d\" at 0: an integer is required")),
    ReferenceFormatCase(
      "%d", [.positiveInfinity], .error("unsupported value for \"%d\" at 0: an integer is required")
    ),
    ReferenceFormatCase("%e", [number("0")], .ok("0.000000e+00")),
    ReferenceFormatCase("%e", [number("123456")], .ok("1.234560e+05")),
    ReferenceFormatCase("%e", [number("-3.14159")], .ok("-3.141590e+00")),
    ReferenceFormatCase("%e", [number("2.5")], .ok("2.500000e+00")),
    ReferenceFormatCase("%e", [number("3.5")], .ok("3.500000e+00")),
    ReferenceFormatCase("%e", [number("100000")], .ok("1.000000e+05")),
    ReferenceFormatCase("%e", [number("1e+06")], .ok("1.000000e+06")),
    ReferenceFormatCase("%e", [number("0.0000001")], .ok("1.000000e-07")),
    ReferenceFormatCase("%e", [number("1.234567e+06")], .ok("1.234567e+06")),
    ReferenceFormatCase("%e", [.positiveInfinity], .ok("+Inf")),
    ReferenceFormatCase("%e", [.negativeInfinity], .ok("-Inf")),
    ReferenceFormatCase("%.2e", [number("0")], .ok("0.00e+00")),
    ReferenceFormatCase("%.2e", [number("123456")], .ok("1.23e+05")),
    ReferenceFormatCase("%.2e", [number("-3.14159")], .ok("-3.14e+00")),
    ReferenceFormatCase("%.2e", [number("2.5")], .ok("2.50e+00")),
    ReferenceFormatCase("%.2e", [number("3.5")], .ok("3.50e+00")),
    ReferenceFormatCase("%.2e", [number("100000")], .ok("1.00e+05")),
    ReferenceFormatCase("%.2e", [number("1e+06")], .ok("1.00e+06")),
    ReferenceFormatCase("%.2e", [number("0.0000001")], .ok("1.00e-07")),
    ReferenceFormatCase("%.2e", [number("1.234567e+06")], .ok("1.23e+06")),
    ReferenceFormatCase("%.2e", [.positiveInfinity], .ok("+Inf")),
    ReferenceFormatCase("%.2e", [.negativeInfinity], .ok("-Inf")),
    ReferenceFormatCase("%10.3f", [number("0")], .ok("     0.000")),
    ReferenceFormatCase("%10.3f", [number("123456")], .ok("123456.000")),
    ReferenceFormatCase("%10.3f", [number("-3.14159")], .ok("    -3.142")),
    ReferenceFormatCase("%10.3f", [number("2.5")], .ok("     2.500")),
    ReferenceFormatCase("%10.3f", [number("3.5")], .ok("     3.500")),
    ReferenceFormatCase("%10.3f", [number("100000")], .ok("100000.000")),
    ReferenceFormatCase("%10.3f", [number("1e+06")], .ok("1000000.000")),
    ReferenceFormatCase("%10.3f", [number("0.0000001")], .ok("     0.000")),
    ReferenceFormatCase("%10.3f", [number("1.234567e+06")], .ok("1234567.000")),
    ReferenceFormatCase("%10.3f", [.positiveInfinity], .ok("      +Inf")),
    ReferenceFormatCase("%10.3f", [.negativeInfinity], .ok("      -Inf")),
    ReferenceFormatCase("%-10.3f|", [number("0")], .ok("0.000     |")),
    ReferenceFormatCase("%-10.3f|", [number("123456")], .ok("123456.000|")),
    ReferenceFormatCase("%-10.3f|", [number("-3.14159")], .ok("-3.142    |")),
    ReferenceFormatCase("%-10.3f|", [number("2.5")], .ok("2.500     |")),
    ReferenceFormatCase("%-10.3f|", [number("3.5")], .ok("3.500     |")),
    ReferenceFormatCase("%-10.3f|", [number("100000")], .ok("100000.000|")),
    ReferenceFormatCase("%-10.3f|", [number("1e+06")], .ok("1000000.000|")),
    ReferenceFormatCase("%-10.3f|", [number("0.0000001")], .ok("0.000     |")),
    ReferenceFormatCase("%-10.3f|", [number("1.234567e+06")], .ok("1234567.000|")),
    ReferenceFormatCase("%-10.3f|", [.positiveInfinity], .ok("+Inf      |")),
    ReferenceFormatCase("%-10.3f|", [.negativeInfinity], .ok("-Inf      |")),
    ReferenceFormatCase("%010.3f", [number("0")], .ok("000000.000")),
    ReferenceFormatCase("%010.3f", [number("123456")], .ok("123456.000")),
    ReferenceFormatCase("%010.3f", [number("-3.14159")], .ok("-00003.142")),
    ReferenceFormatCase("%010.3f", [number("2.5")], .ok("000002.500")),
    ReferenceFormatCase("%010.3f", [number("3.5")], .ok("000003.500")),
    ReferenceFormatCase("%010.3f", [number("100000")], .ok("100000.000")),
    ReferenceFormatCase("%010.3f", [number("1e+06")], .ok("1000000.000")),
    ReferenceFormatCase("%010.3f", [number("0.0000001")], .ok("000000.000")),
    ReferenceFormatCase("%010.3f", [number("1.234567e+06")], .ok("1234567.000")),
    ReferenceFormatCase("%010.3f", [.positiveInfinity], .ok("      +Inf")),
    ReferenceFormatCase("%010.3f", [.negativeInfinity], .ok("      -Inf")),
    ReferenceFormatCase("%-010.3f", [number("0")], .ok("000000.000")),
    ReferenceFormatCase("%-010.3f", [number("123456")], .ok("123456.000")),
    ReferenceFormatCase("%-010.3f", [number("-3.14159")], .ok("-00003.142")),
    ReferenceFormatCase("%-010.3f", [number("2.5")], .ok("000002.500")),
    ReferenceFormatCase("%-010.3f", [number("3.5")], .ok("000003.500")),
    ReferenceFormatCase("%-010.3f", [number("100000")], .ok("100000.000")),
    ReferenceFormatCase("%-010.3f", [number("1e+06")], .ok("1000000.000")),
    ReferenceFormatCase("%-010.3f", [number("0.0000001")], .ok("000000.000")),
    ReferenceFormatCase("%-010.3f", [number("1.234567e+06")], .ok("1234567.000")),
    ReferenceFormatCase("%-010.3f", [.positiveInfinity], .ok("+Inf      ")),
    ReferenceFormatCase("%-010.3f", [.negativeInfinity], .ok("-Inf      ")),
    ReferenceFormatCase("%+.3g", [number("0")], .ok("+0")),
    ReferenceFormatCase("%+.3g", [number("123456")], .ok("+1.23e+05")),
    ReferenceFormatCase("%+.3g", [number("-3.14159")], .ok("-3.14")),
    ReferenceFormatCase("%+.3g", [number("2.5")], .ok("+2.5")),
    ReferenceFormatCase("%+.3g", [number("3.5")], .ok("+3.5")),
    ReferenceFormatCase("%+.3g", [number("100000")], .ok("+1e+05")),
    ReferenceFormatCase("%+.3g", [number("1e+06")], .ok("+1e+06")),
    ReferenceFormatCase("%+.3g", [number("0.0000001")], .ok("+1e-07")),
    ReferenceFormatCase("%+.3g", [number("1.234567e+06")], .ok("+1.23e+06")),
    ReferenceFormatCase("%+.3g", [.positiveInfinity], .ok("+Inf")),
    ReferenceFormatCase("%+.3g", [.negativeInfinity], .ok("-Inf")),
    ReferenceFormatCase("% e", [number("0")], .ok(" 0.000000e+00")),
    ReferenceFormatCase("% e", [number("123456")], .ok(" 1.234560e+05")),
    ReferenceFormatCase("% e", [number("-3.14159")], .ok("-3.141590e+00")),
    ReferenceFormatCase("% e", [number("2.5")], .ok(" 2.500000e+00")),
    ReferenceFormatCase("% e", [number("3.5")], .ok(" 3.500000e+00")),
    ReferenceFormatCase("% e", [number("100000")], .ok(" 1.000000e+05")),
    ReferenceFormatCase("% e", [number("1e+06")], .ok(" 1.000000e+06")),
    ReferenceFormatCase("% e", [number("0.0000001")], .ok(" 1.000000e-07")),
    ReferenceFormatCase("% e", [number("1.234567e+06")], .ok(" 1.234567e+06")),
    ReferenceFormatCase("% e", [.positiveInfinity], .ok(" Inf")),
    ReferenceFormatCase("% e", [.negativeInfinity], .ok("-Inf")),
    ReferenceFormatCase("%f", [number("0")], .ok("0.000000")),
    ReferenceFormatCase("%f", [number("123456")], .ok("123456.000000")),
    ReferenceFormatCase("%f", [number("-3.14159")], .ok("-3.141590")),
    ReferenceFormatCase("%f", [number("2.5")], .ok("2.500000")),
    ReferenceFormatCase("%f", [number("3.5")], .ok("3.500000")),
    ReferenceFormatCase("%f", [number("100000")], .ok("100000.000000")),
    ReferenceFormatCase("%f", [number("1e+06")], .ok("1000000.000000")),
    ReferenceFormatCase("%f", [number("0.0000001")], .ok("0.000000")),
    ReferenceFormatCase("%f", [number("1.234567e+06")], .ok("1234567.000000")),
    ReferenceFormatCase("%f", [.positiveInfinity], .ok("+Inf")),
    ReferenceFormatCase("%f", [.negativeInfinity], .ok("-Inf")),
    ReferenceFormatCase("%010f", [number("0")], .ok("000.000000")),
    ReferenceFormatCase("%010f", [number("123456")], .ok("123456.000000")),
    ReferenceFormatCase("%010f", [number("-3.14159")], .ok("-03.141590")),
    ReferenceFormatCase("%010f", [number("2.5")], .ok("002.500000")),
    ReferenceFormatCase("%010f", [number("3.5")], .ok("003.500000")),
    ReferenceFormatCase("%010f", [number("100000")], .ok("100000.000000")),
    ReferenceFormatCase("%010f", [number("1e+06")], .ok("1000000.000000")),
    ReferenceFormatCase("%010f", [number("0.0000001")], .ok("000.000000")),
    ReferenceFormatCase("%010f", [number("1.234567e+06")], .ok("1234567.000000")),
    ReferenceFormatCase("%010f", [.positiveInfinity], .ok("      +Inf")),
    ReferenceFormatCase("%010f", [.negativeInfinity], .ok("      -Inf")),
    ReferenceFormatCase("% f", [number("0")], .ok(" 0.000000")),
    ReferenceFormatCase("% f", [number("123456")], .ok(" 123456.000000")),
    ReferenceFormatCase("% f", [number("-3.14159")], .ok("-3.141590")),
    ReferenceFormatCase("% f", [number("2.5")], .ok(" 2.500000")),
    ReferenceFormatCase("% f", [number("3.5")], .ok(" 3.500000")),
    ReferenceFormatCase("% f", [number("100000")], .ok(" 100000.000000")),
    ReferenceFormatCase("% f", [number("1e+06")], .ok(" 1000000.000000")),
    ReferenceFormatCase("% f", [number("0.0000001")], .ok(" 0.000000")),
    ReferenceFormatCase("% f", [number("1.234567e+06")], .ok(" 1234567.000000")),
    ReferenceFormatCase("% f", [.positiveInfinity], .ok(" Inf")),
    ReferenceFormatCase("% f", [.negativeInfinity], .ok("-Inf")),
    ReferenceFormatCase("%+f", [number("0")], .ok("+0.000000")),
    ReferenceFormatCase("%+f", [number("123456")], .ok("+123456.000000")),
    ReferenceFormatCase("%+f", [number("-3.14159")], .ok("-3.141590")),
    ReferenceFormatCase("%+f", [number("2.5")], .ok("+2.500000")),
    ReferenceFormatCase("%+f", [number("3.5")], .ok("+3.500000")),
    ReferenceFormatCase("%+f", [number("100000")], .ok("+100000.000000")),
    ReferenceFormatCase("%+f", [number("1e+06")], .ok("+1000000.000000")),
    ReferenceFormatCase("%+f", [number("0.0000001")], .ok("+0.000000")),
    ReferenceFormatCase("%+f", [number("1.234567e+06")], .ok("+1234567.000000")),
    ReferenceFormatCase("%+f", [.positiveInfinity], .ok("+Inf")),
    ReferenceFormatCase("%+f", [.negativeInfinity], .ok("-Inf")),
    ReferenceFormatCase("%G", [number("0")], .ok("0")),
    ReferenceFormatCase("%G", [number("123456")], .ok("123456")),
    ReferenceFormatCase("%G", [number("-3.14159")], .ok("-3.14159")),
    ReferenceFormatCase("%G", [number("2.5")], .ok("2.5")),
    ReferenceFormatCase("%G", [number("3.5")], .ok("3.5")),
    ReferenceFormatCase("%G", [number("100000")], .ok("100000")),
    ReferenceFormatCase("%G", [number("1e+06")], .ok("1E+06")),
    ReferenceFormatCase("%G", [number("0.0000001")], .ok("1E-07")),
    ReferenceFormatCase("%G", [number("1.234567e+06")], .ok("1.234567E+06")),
    ReferenceFormatCase("%G", [.positiveInfinity], .ok("+Inf")),
    ReferenceFormatCase("%G", [.negativeInfinity], .ok("-Inf")),
    ReferenceFormatCase("%.0f", [number("0")], .ok("0")),
    ReferenceFormatCase("%.0f", [number("123456")], .ok("123456")),
    ReferenceFormatCase("%.0f", [number("-3.14159")], .ok("-3")),
    ReferenceFormatCase("%.0f", [number("2.5")], .ok("2")),
    ReferenceFormatCase("%.0f", [number("3.5")], .ok("4")),
    ReferenceFormatCase("%.0f", [number("100000")], .ok("100000")),
    ReferenceFormatCase("%.0f", [number("1e+06")], .ok("1000000")),
    ReferenceFormatCase("%.0f", [number("0.0000001")], .ok("0")),
    ReferenceFormatCase("%.0f", [number("1.234567e+06")], .ok("1234567")),
    ReferenceFormatCase("%.0f", [.positiveInfinity], .ok("+Inf")),
    ReferenceFormatCase("%.0f", [.negativeInfinity], .ok("-Inf")),
    ReferenceFormatCase("%g", [number("0")], .ok("0")),
    ReferenceFormatCase("%g", [number("123456")], .ok("123456")),
    ReferenceFormatCase("%g", [number("-3.14159")], .ok("-3.14159")),
    ReferenceFormatCase("%g", [number("2.5")], .ok("2.5")),
    ReferenceFormatCase("%g", [number("3.5")], .ok("3.5")),
    ReferenceFormatCase("%g", [number("100000")], .ok("100000")),
    ReferenceFormatCase("%g", [number("1e+06")], .ok("1e+06")),
    ReferenceFormatCase("%g", [number("0.0000001")], .ok("1e-07")),
    ReferenceFormatCase("%g", [number("1.234567e+06")], .ok("1.234567e+06")),
    ReferenceFormatCase("%g", [.positiveInfinity], .ok("+Inf")),
    ReferenceFormatCase("%g", [.negativeInfinity], .ok("-Inf")),
    ReferenceFormatCase("%.3g", [number("0")], .ok("0")),
    ReferenceFormatCase("%.3g", [number("123456")], .ok("1.23e+05")),
    ReferenceFormatCase("%.3g", [number("-3.14159")], .ok("-3.14")),
    ReferenceFormatCase("%.3g", [number("2.5")], .ok("2.5")),
    ReferenceFormatCase("%.3g", [number("3.5")], .ok("3.5")),
    ReferenceFormatCase("%.3g", [number("100000")], .ok("1e+05")),
    ReferenceFormatCase("%.3g", [number("1e+06")], .ok("1e+06")),
    ReferenceFormatCase("%.3g", [number("0.0000001")], .ok("1e-07")),
    ReferenceFormatCase("%.3g", [number("1.234567e+06")], .ok("1.23e+06")),
    ReferenceFormatCase("%.3g", [.positiveInfinity], .ok("+Inf")),
    ReferenceFormatCase("%.3g", [.negativeInfinity], .ok("-Inf")),
    ReferenceFormatCase("%#f", [number("0")], .ok("0.000000")),
    ReferenceFormatCase("%#f", [number("123456")], .ok("123456.000000")),
    ReferenceFormatCase("%#f", [number("-3.14159")], .ok("-3.141590")),
    ReferenceFormatCase("%#f", [number("2.5")], .ok("2.500000")),
    ReferenceFormatCase("%#f", [number("3.5")], .ok("3.500000")),
    ReferenceFormatCase("%#f", [number("100000")], .ok("100000.000000")),
    ReferenceFormatCase("%#f", [number("1e+06")], .ok("1000000.000000")),
    ReferenceFormatCase("%#f", [number("0.0000001")], .ok("0.000000")),
    ReferenceFormatCase("%#f", [number("1.234567e+06")], .ok("1234567.000000")),
    ReferenceFormatCase("%#f", [.positiveInfinity], .ok("+Inf")),
    ReferenceFormatCase("%#f", [.negativeInfinity], .ok("-Inf")),
    ReferenceFormatCase("%#g", [number("0")], .ok("0")),
    ReferenceFormatCase("%#g", [number("123456")], .ok("123456")),
    ReferenceFormatCase("%#g", [number("-3.14159")], .ok("-3.14159")),
    ReferenceFormatCase("%#g", [number("2.5")], .ok("2.5")),
    ReferenceFormatCase("%#g", [number("3.5")], .ok("3.5")),
    ReferenceFormatCase("%#g", [number("100000")], .ok("100000")),
    ReferenceFormatCase("%#g", [number("1e+06")], .ok("1e+06")),
    ReferenceFormatCase("%#g", [number("0.0000001")], .ok("1e-07")),
    ReferenceFormatCase("%#g", [number("1.234567e+06")], .ok("1.234567e+06")),
    ReferenceFormatCase("%#g", [.positiveInfinity], .ok("+Inf")),
    ReferenceFormatCase("%#g", [.negativeInfinity], .ok("-Inf")),
    ReferenceFormatCase("%.0e", [number("0")], .ok("0e+00")),
    ReferenceFormatCase("%.0e", [number("123456")], .ok("1e+05")),
    ReferenceFormatCase("%.0e", [number("-3.14159")], .ok("-3e+00")),
    ReferenceFormatCase("%.0e", [number("2.5")], .ok("2e+00")),
    ReferenceFormatCase("%.0e", [number("3.5")], .ok("4e+00")),
    ReferenceFormatCase("%.0e", [number("100000")], .ok("1e+05")),
    ReferenceFormatCase("%.0e", [number("1e+06")], .ok("1e+06")),
    ReferenceFormatCase("%.0e", [number("0.0000001")], .ok("1e-07")),
    ReferenceFormatCase("%.0e", [number("1.234567e+06")], .ok("1e+06")),
    ReferenceFormatCase("%.0e", [.positiveInfinity], .ok("+Inf")),
    ReferenceFormatCase("%.0e", [.negativeInfinity], .ok("-Inf")),
    ReferenceFormatCase("%.0g", [number("0")], .ok("0")),
    ReferenceFormatCase("%.0g", [number("123456")], .ok("1e+05")),
    ReferenceFormatCase("%.0g", [number("-3.14159")], .ok("-3")),
    ReferenceFormatCase("%.0g", [number("2.5")], .ok("2")),
    ReferenceFormatCase("%.0g", [number("3.5")], .ok("4")),
    ReferenceFormatCase("%.0g", [number("100000")], .ok("1e+05")),
    ReferenceFormatCase("%.0g", [number("1e+06")], .ok("1e+06")),
    ReferenceFormatCase("%.0g", [number("0.0000001")], .ok("1e-07")),
    ReferenceFormatCase("%.0g", [number("1.234567e+06")], .ok("1e+06")),
    ReferenceFormatCase("%.0g", [.positiveInfinity], .ok("+Inf")),
    ReferenceFormatCase("%.0g", [.negativeInfinity], .ok("-Inf")),
    ReferenceFormatCase("%.100000000f", [number("0")], .ok("%!(NOVERB)%!(EXTRA *big.Float=0)")),
    ReferenceFormatCase(
      "%.100000000f", [number("123456")], .ok("%!(NOVERB)%!(EXTRA *big.Float=123456)")),
    ReferenceFormatCase(
      "%.100000000f", [number("-3.14159")], .ok("%!(NOVERB)%!(EXTRA *big.Float=-3.14159)")),
    ReferenceFormatCase("%.100000000f", [number("2.5")], .ok("%!(NOVERB)%!(EXTRA *big.Float=2.5)")),
    ReferenceFormatCase("%.100000000f", [number("3.5")], .ok("%!(NOVERB)%!(EXTRA *big.Float=3.5)")),
    ReferenceFormatCase(
      "%.100000000f", [number("100000")], .ok("%!(NOVERB)%!(EXTRA *big.Float=100000)")),
    ReferenceFormatCase(
      "%.100000000f", [number("1e+06")], .ok("%!(NOVERB)%!(EXTRA *big.Float=1e+06)")),
    ReferenceFormatCase(
      "%.100000000f", [number("0.0000001")], .ok("%!(NOVERB)%!(EXTRA *big.Float=1e-07)")),
    ReferenceFormatCase(
      "%.100000000f", [number("1.234567e+06")], .ok("%!(NOVERB)%!(EXTRA *big.Float=1.234567e+06)")),
    ReferenceFormatCase(
      "%.100000000f", [.positiveInfinity], .ok("%!(NOVERB)%!(EXTRA *big.Float=+Inf)")),
    ReferenceFormatCase(
      "%.100000000f", [.negativeInfinity], .ok("%!(NOVERB)%!(EXTRA *big.Float=-Inf)")),
    ReferenceFormatCase("%5.f", [number("0")], .ok("    0")),
    ReferenceFormatCase("%5.f", [number("123456")], .ok("123456")),
    ReferenceFormatCase("%5.f", [number("-3.14159")], .ok("   -3")),
    ReferenceFormatCase("%5.f", [number("2.5")], .ok("    2")),
    ReferenceFormatCase("%5.f", [number("3.5")], .ok("    4")),
    ReferenceFormatCase("%5.f", [number("100000")], .ok("100000")),
    ReferenceFormatCase("%5.f", [number("1e+06")], .ok("1000000")),
    ReferenceFormatCase("%5.f", [number("0.0000001")], .ok("    0")),
    ReferenceFormatCase("%5.f", [number("1.234567e+06")], .ok("1234567")),
    ReferenceFormatCase("%5.f", [.positiveInfinity], .ok(" +Inf")),
    ReferenceFormatCase("%5.f", [.negativeInfinity], .ok(" -Inf")),
    ReferenceFormatCase("%E", [number("0")], .ok("0.000000E+00")),
    ReferenceFormatCase("%E", [number("123456")], .ok("1.234560E+05")),
    ReferenceFormatCase("%E", [number("-3.14159")], .ok("-3.141590E+00")),
    ReferenceFormatCase("%E", [number("2.5")], .ok("2.500000E+00")),
    ReferenceFormatCase("%E", [number("3.5")], .ok("3.500000E+00")),
    ReferenceFormatCase("%E", [number("100000")], .ok("1.000000E+05")),
    ReferenceFormatCase("%E", [number("1e+06")], .ok("1.000000E+06")),
    ReferenceFormatCase("%E", [number("0.0000001")], .ok("1.000000E-07")),
    ReferenceFormatCase("%E", [number("1.234567e+06")], .ok("1.234567E+06")),
    ReferenceFormatCase("%E", [.positiveInfinity], .ok("+Inf")),
    ReferenceFormatCase("%E", [.negativeInfinity], .ok("-Inf")),
    ReferenceFormatCase(
      "%f", [.true], .error("unsupported value for \"%f\" at 0: number required, but have bool")),
    ReferenceFormatCase("%5t", [.true], .ok("true")),
    ReferenceFormatCase(
      "%t", [number("1")],
      .error("unsupported value for \"%t\" at 0: bool required, but have number")),
    ReferenceFormatCase("%10v", [number("12")], .ok("        12")),
    ReferenceFormatCase("%05v", [.string("ab")], .ok("000ab")),
    ReferenceFormatCase("%-05s", [.string("ab")], .ok("ab000")),
    ReferenceFormatCase("%.0s", [.string("hello")], .ok("hello")),
    ReferenceFormatCase("%.s", [.string("hello")], .ok("hello")),
    ReferenceFormatCase("%5.1q", [.string("héllo")], .ok("  \"h\"")),
    ReferenceFormatCase(
      "%q", [.string("<a&b>\u{2028}")], .ok("\"\\u003ca\\u0026b\\u003e\\u2028\"")),
    ReferenceFormatCase(
      "%v", [number("0.333333333333333333333333333333333333")],
      .ok("0.333333333333333333333333333333333333")),
    ReferenceFormatCase("%v", [number("1e+21")], .ok("1e+21")),
    ReferenceFormatCase("%v", [number("-0.0000001")], .ok("-1e-07")),
    ReferenceFormatCase("%5.2v", [.string("hello")], .ok("hello")),
    ReferenceFormatCase(
      "%[100000000000000000000]s", [.string("x")],
      .error(
        "not enough arguments for \"%[100000000000000000000]s\" at 0: need index 7766279631452241920 but have 1 total"
      )),
    ReferenceFormatCase("%[18446744073709551617]s", [.string("x")], .ok("x")),
    ReferenceFormatCase(
      "%[9223372036854775808]s", [.string("x")],
      .error(
        "argument index too large in \"%[9223372036854775808]s\" at 0"
      )),
    ReferenceFormatCase("%d", [.string("12")], .ok("12")),
    ReferenceFormatCase(
      "%d", [.string("x")], .error("unsupported value for \"%d\" at 0: a number is required")),
    ReferenceFormatCase("%s", [number("12")], .ok("12")),
    ReferenceFormatCase(
      "%s", [number("1e+100")],
      .ok(
        "10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000"
      )),
    ReferenceFormatCase("%☃", [.true], .error("unrecognized format character '☃' at offset 1")),
    ReferenceFormatCase("%[2]s %s", [.string("a"), .string("b"), .string("c")], .ok("b c")),
    ReferenceFormatCase("%[2]s %[1]s", [.string("a"), .string("b")], .ok("b a")),
    ReferenceFormatCase("%s %[1]s", [.string("a")], .ok("a a")),
    ReferenceFormatCase(
      "%[1]s", [.string("a"), .string("b")],
      .error("too many arguments; only 1 used by format string")),
    ReferenceFormatCase(
      "%[2]s", [.string("a"), .string("b"), .string("c")],
      .error("too many arguments; only 2 used by format string")),
    ReferenceFormatCase("%%%s%%", [.string("a")], .ok("%a%")),
    ReferenceFormatCase("é%s", [.string("a")], .ok("éa")),
    ReferenceFormatCase(
      "%s é %☃", [.string("a")], .error("unrecognized format character '☃' at offset 7")),
    ReferenceFormatCase(
      "%s é %", [.string("a")], .error("invalid format string starting at offset 7")),
    ReferenceFormatCase(
      "%s é %1", [.string("a")], .error("invalid format string starting at offset 8")),
    ReferenceFormatCase("%v", [.list([.string("a")])], .ok(#"["a"]"#)),
    ReferenceFormatCase("%#v", [.list([.string("a")])], .ok(#"["a"]"#)),
    ReferenceFormatCase("%v", [.null(.string)], .ok("null")),
    ReferenceFormatCase("%#v", [.null(.string)], .ok("null")),
    ReferenceFormatCase("%10v", [.null(.string)], .ok("      null")),
    ReferenceFormatCase("%v", [.map(["a": .false, "b": .true])], .ok(#"{"a":false,"b":true}"#)),
    ReferenceFormatCase("%v", [.set([.number(1), .number(2)])], .ok("[1,2]")),
    ReferenceFormatCase(
      "%v", [.object(["a": .null(.string), "b": .true])], .ok(#"{"a":null,"b":true}"#)),
    ReferenceFormatCase("%v", [.tuple([.true, .null(.dynamic)])], .ok("[true,null]")),
    ReferenceFormatCase(
      "%s", [.emptyList(of: .string)],
      .error(#"unsupported value for "%s" at 0: string required, but have list of string"#)),
  ])
func formatGivesTheReferenceResults(_ test: ReferenceFormatCase) {
  #expect(
    referenceResult { try CtyFunction.format.call([.string(test.format)] + test.args) } == test.want
  )
}

@Test func formatWithAWidthOfMillionsPads() throws {
  // A width can have up to seven digits, as in Go's fmt.
  let got = try CtyFunction.format(.string("%9999999d|"), .number(42)).stringValue
  #expect(got.utf8.count == 10_000_000)
  #expect(got.hasPrefix("     ") && got.hasSuffix(" 42|"))
}

@Test func formatWithAnArgumentIndexThatWrapsAroundToZeroFails() {
  // 2**64 wraps around to zero, which is no index.
  #expect(throws: CtyError.self) {
    try CtyFunction.format(.string("%[18446744073709551616]s"), .string("x"))
  }
}

@Test(
  "formatList gives the results of go-cty",
  arguments: try [
    ReferenceFormatCase(
      "%s", [], .error(#"not enough arguments for "%s" at 0: need index 1 but have 0 total"#)),
    ReferenceFormatCase(
      "%s", [.string("a"), .string("b")],
      .error("error on format iteration 0: too many arguments; only 1 used by format string")),
    ReferenceFormatCase(
      "%s", [.list([.string("a"), .string("b")]), .string("c")],
      .error("error on format iteration 0: too many arguments; only 1 used by format string")),
    ReferenceFormatCase(
      "%s", [.map(["a": .string("b")])],
      .error(
        #"error on format iteration 0: unsupported value for "%s" at 0: string required, but have map of string"#
      )),
  ])
func formatListGivesTheReferenceErrors(_ test: ReferenceFormatCase) {
  #expect(
    referenceResult { try CtyFunction.formatList.call([.string(test.format)] + test.args) }
      == test.want)
}

@Test func formatListIteratesSetsAndTuples() throws {
  let got = try CtyFunction.formatList(
    .string("%s %s"), .set([.string("b"), .string("a")]), .tuple([.string("x"), .true]))
  #expect(try got == .list([.string("a x"), .string("b true")]))
}

@Test func formatListOfAnEmptyListAndAnUnknownIsEmpty() throws {
  let got = try CtyFunction.formatList(.string("%s %s"), .emptyList(of: .string), .unknown(.string))
  #expect(got == .emptyList(of: .string))
}

@Test func formatListWithAnUnknownListIsUnknown() throws {
  let got = try CtyFunction.formatList(
    .string("%v %v"), .list([.string("a")]), CtyValue.unknown(.list(.string)).refinedAsNotNull())
  #expect(got == CtyValue.unknown(.list(.string)).refinedAsNotNull())
}

@Test func formatWidthTooLargeForMemoryIsAnError() throws {
  #expect(throws: (any Error).self) {
    try CtyFunction.format.call([.string("%9223372036854775807s"), .string("a")])
  }
  // Go gives this text for a number, because it stops reading the width.
  let number = try CtyFunction.format.call([.string("%99999999999d"), .number(1)])
  #expect(number == .string("%!(NOVERB)%!(EXTRA *big.Int=1)"))
}
