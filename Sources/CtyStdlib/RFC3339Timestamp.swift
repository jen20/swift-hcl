import Cty

extension FixedZoneTime {
  /// The time of an RFC 3339 timestamp, such as `2006-01-02T15:04:05.5Z` or
  /// `2006-01-02T15:04:05-07:00`.
  init(rfc3339 text: String) throws(CtyError) {
    var parser = TimestampParser(rest: Array(text.utf8)[...])
    self = try parser.parse()
  }
}

/// Reads an RFC 3339 timestamp, one field at a time.
private struct TimestampParser {
  /// The text that the parser did not read yet.
  var rest: ArraySlice<UInt8>

  mutating func parse() throws(CtyError) -> FixedZoneTime {
    let year = try number("year", digits: 4, in: 0...9999)
    try separator("-")
    let month = try number("month", digits: 2, in: 1...12)
    try separator("-")
    let day = try number(
      "day of month", digits: 2, in: 1...FixedZoneTime.daysIn(month: month, year: year))
    guard skip("T") else { throw invalid("missing required time introducer 'T'") }
    let hour = try number("hour", digits: 2, in: 0...23)
    try separator(":")
    let minute = try number("minute", digits: 2, in: 0...59)
    try separator(":")
    let second = try number("second", digits: 2, in: 0...59)
    let nanosecond = try fraction()
    let offset = try zoneOffset()
    guard rest.isEmpty else { throw invalid("unexpected \(quotedRest) after the UTC offset") }
    return FixedZoneTime(
      year: year, month: month, day: day, hour: hour, minute: minute, second: second,
      nanosecond: nanosecond, offset: offset)
  }

  /// Reads a number with exactly the given count of digits.
  private mutating func number(_ field: String, digits count: Int, in range: ClosedRange<Int>)
    throws(CtyError) -> Int
  {
    guard let first = rest.first else { throw invalid("end of string before \(field)") }
    guard first.isASCIIDigit else { throw invalid("cannot use \(quotedRest) as \(field)") }
    let digits = rest.prefix(count).prefix(while: \.isASCIIDigit)
    guard digits.count == count else {
      throw invalid("\(field) must have exactly \(count == 4 ? "four" : "two") digits")
    }
    let value = digits.reduce(0) { $0 * 10 + Int($1 - UInt8(ascii: "0")) }
    guard range.contains(value) else {
      throw invalid(
        "\(field) must be between \(range.lowerBound) and \(range.upperBound) inclusive")
    }
    rest = rest.dropFirst(count)
    return value
  }

  private mutating func separator(_ separator: Unicode.Scalar) throws(CtyError) {
    if skip(separator) { return }
    let expected = quoteString(String(separator))
    throw rest.isEmpty
      ? invalid("end of string where \(expected) is expected")
      : invalid("found \(quotedRest) where \(expected) is expected")
  }

  /// Reads the optional fraction of a second, in nanoseconds. Digits after
  /// the ninth have no effect.
  private mutating func fraction() throws(CtyError) -> Int {
    guard let digit = rest.dropFirst().first, digit.isASCIIDigit else { return 0 }
    guard skip(".") else {
      if rest.first == UInt8(ascii: ",") {
        throw invalid("the fraction of a second must start with a period")
      }
      return 0
    }
    let digits = rest.prefix(while: \.isASCIIDigit)
    rest = rest.dropFirst(digits.count)
    var result = 0
    var scale = 100_000_000
    for digit in digits.prefix(9) {
      result += Int(digit - UInt8(ascii: "0")) * scale
      scale /= 10
    }
    return result
  }

  /// Reads the offset from UTC, in seconds: `Z`, or a sign with hours and
  /// minutes.
  private mutating func zoneOffset() throws(CtyError) -> Int {
    if rest.isEmpty { throw invalid("end of string before UTC offset") }
    if skip("Z") { return 0 }
    let sign: Int
    if skip("+") {
      sign = 1
    } else if skip("-") {
      sign = -1
    } else {
      throw invalid("cannot use \(quotedRest) as UTC offset")
    }
    let hours = try number("hour of the UTC offset", digits: 2, in: 0...23)
    try separator(":")
    let minutes = try number("minute of the UTC offset", digits: 2, in: 0...59)
    return sign * (hours * 60 + minutes) * 60
  }

  /// Reads the character if it is next.
  private mutating func skip(_ character: Unicode.Scalar) -> Bool {
    guard rest.first == UInt8(ascii: character) else { return false }
    rest = rest.dropFirst()
    return true
  }

  private var quotedRest: String { quoteString(String(decoding: rest, as: UTF8.self)) }

  private func invalid(_ reason: String) -> CtyError {
    CtyError("not a valid RFC3339 timestamp: \(reason)")
  }
}
