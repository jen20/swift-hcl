import Cty

/// The nanoseconds in a duration such as `"300ms"`, `"-1.5h"` or `"2h45m"`:
/// a sequence of decimal numbers, each with an optional fraction and a unit,
/// and an optional sign at the start. The units are `ns`, `us` (or `µs`),
/// `ms`, `s`, `m` and `h`.
func parseDuration(_ text: String) throws(CtyError) -> Int64 {
  var parser = DurationParser(text: text)
  return try parser.parse()
}

private struct DurationParser {
  /// The whole duration, for error messages.
  let text: String
  /// The text that the parser did not read yet.
  var rest: ArraySlice<UInt8>

  /// The largest size of a duration, which only a negative one can have.
  private static let maximumMagnitude = Int64.min.magnitude

  init(text: String) {
    self.text = text
    self.rest = Array(text.utf8)[...]
  }

  mutating func parse() throws(CtyError) -> Int64 {
    let isNegative = rest.first == UInt8(ascii: "-")
    if isNegative || rest.first == UInt8(ascii: "+") { rest = rest.dropFirst() }
    // Zero is the only number that needs no unit.
    if rest.elementsEqual("0".utf8) { return 0 }
    if rest.isEmpty { throw invalid }

    var total: UInt64 = 0
    while !rest.isEmpty {
      total = try within(total + part())
    }
    if isNegative { return Int64(truncatingIfNeeded: 0 &- total) }
    guard let result = Int64(exactly: total) else { throw invalid }
    return result
  }

  /// Reads one number and its unit, in nanoseconds.
  private mutating func part() throws(CtyError) -> UInt64 {
    let wholeDigits = digits()
    var fractionDigits: ArraySlice<UInt8> = []
    if rest.first == UInt8(ascii: ".") {
      rest = rest.dropFirst()
      fractionDigits = digits()
    }
    if wholeDigits.isEmpty && fractionDigits.isEmpty { throw invalid }

    var whole: UInt64 = 0
    for digit in wholeDigits {
      let (product, overflow) = whole.multipliedReportingOverflow(by: 10)
      if overflow { throw invalid }
      whole = try within(product + UInt64(digit - UInt8(ascii: "0")))
    }
    let unit = try unit()
    let (nanoseconds, overflow) = whole.multipliedReportingOverflow(by: unit)
    if overflow { throw invalid }
    return try within(within(nanoseconds) + fraction(fractionDigits, of: unit))
  }

  /// The part of the unit that the digits after the period give, rounded
  /// down. Digits that do not fit in 63 bits have no effect.
  private func fraction(_ digits: ArraySlice<UInt8>, of unit: UInt64) -> UInt64 {
    var numerator: UInt64 = 0
    var denominator = 1.0
    for digit in digits {
      if numerator > UInt64(Int64.max) / 10 { break }
      let next = numerator * 10 + UInt64(digit - UInt8(ascii: "0"))
      if next > Self.maximumMagnitude { break }
      numerator = next
      denominator *= 10
    }
    return UInt64(Double(numerator) * (Double(unit) / denominator))
  }

  private mutating func digits() -> ArraySlice<UInt8> {
    let digits = rest.prefix(while: \.isASCIIDigit)
    rest = rest.dropFirst(digits.count)
    return digits
  }

  /// Reads a unit, as its count of nanoseconds.
  private mutating func unit() throws(CtyError) -> UInt64 {
    let bytes = rest.prefix { !$0.isASCIIDigit && $0 != UInt8(ascii: ".") }
    rest = rest.dropFirst(bytes.count)
    let name = String(decoding: bytes, as: UTF8.self)
    switch name {
    case "": throw CtyError("missing unit in duration \(quoteString(text))")
    case "ns": return 1
    // The micro sign, and the Greek letter mu.
    case "us", "\u{B5}s", "\u{3BC}s": return 1_000
    case "ms": return 1_000_000
    case "s": return 1_000_000_000
    case "m": return 60_000_000_000
    case "h": return 3_600_000_000_000
    default:
      throw CtyError("unknown unit \(quoteString(name)) in duration \(quoteString(text))")
    }
  }

  /// The value, if a duration can be that long.
  private func within(_ value: UInt64) throws(CtyError) -> UInt64 {
    guard value <= Self.maximumMagnitude else { throw invalid }
    return value
  }

  private var invalid: CtyError { CtyError("invalid duration \(quoteString(text))") }
}
