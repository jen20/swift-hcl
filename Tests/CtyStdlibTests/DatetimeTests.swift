import Cty
import CtyStdlib
import Testing

/// The time of the test, 2006-01-02 15:04:05 UTC, in RFC 3339.
private let timeValue = CtyValue.string("2006-01-02T15:04:05Z")

@Test(
  "TestFormatDate",
  arguments: [
    // pointless, but valid
    FormatCase(.string(""), [], .string("")),
    FormatCase(.string("YYYY-MM-DD"), [], .string("2006-01-02")),
    FormatCase(.string("EEE, MMM D ''YY"), [], .string("Mon, Jan 2 '06")),
    FormatCase(.string("hh:mm:ss"), [], .string("15:04:05")),
    FormatCase(.string("H 'o''clock' AA"), [], .string("3 o'clock PM")),
    FormatCase(.string("H 'o''clock'"), [], .string("3 o'clock")),
    FormatCase(.string("hh:mm:ssZZZZ"), [], .string("15:04:05+0000")),
    FormatCase(.string("hh:mm:ssZZZZZ"), [], .string("15:04:05+00:00")),
    FormatCase(.string("MMMM"), [], .string("January")),
    FormatCase(.string("EEEE"), [], .string("Monday")),
    FormatCase(.string("aa"), [], .string("pm")),

    // Some common standard machine-oriented formats
    // RFC3339
    FormatCase(.string("YYYY-MM-DD'T'hh:mm:ssZ"), [], .string("2006-01-02T15:04:05Z")),
    // RFC822
    FormatCase(.string("DD MMM YYYY hh:mm ZZZ"), [], .string("02 Jan 2006 15:04 UTC")),
    // RFC850
    FormatCase(
      .string("EEEE, DD-MMM-YY hh:mm:ss ZZZ"), [], .string("Monday, 02-Jan-06 15:04:05 UTC")),
    // RFC1123
    FormatCase(
      .string("EEE, DD MMM YYYY hh:mm:ss ZZZ"), [], .string("Mon, 02 Jan 2006 15:04:05 UTC")),

    // Invalids
    FormatCase(
      .string("Y"), [], nil, #"invalid date format verb "Y": year must either be "YY" or "YYYY""#),
    FormatCase(
      .string("YYYYY"), [], nil,
      #"invalid date format verb "YYYYY": year must either be "YY" or "YYYY""#),
    FormatCase(.string("A"), [], nil, #"invalid date format verb "A": must be "AA""#),
    FormatCase(.string("a"), [], nil, #"invalid date format verb "a": must be "aa""#),
    FormatCase(.string("'blah blah"), [], nil, "unterminated literal '"),
    FormatCase(.string("'"), [], nil, "unterminated literal '"),
  ])
func formatDate(_ test: FormatCase) {
  expectFormatResult(test) {
    try CtyFunction.formatDate(test.format, timeValue)
  }
}

@Test(
  "TestFormatDate parse errors",
  arguments: [
    ("", "not a valid RFC3339 timestamp: end of string before year"),
    ("2017-01-02", "not a valid RFC3339 timestamp: missing required time introducer 'T'"),
    ("2017-12-02t00:00:00Z", "not a valid RFC3339 timestamp: missing required time introducer 'T'"),
    ("2017:01:02", #"not a valid RFC3339 timestamp: found ":01:02" where "-" is expected"#),
    ("2017", #"not a valid RFC3339 timestamp: end of string where "-" is expected"#),
    ("2017-01-02T", "not a valid RFC3339 timestamp: end of string before hour"),
    ("2017-01-02T00", #"not a valid RFC3339 timestamp: end of string where ":" is expected"#),
    ("2017-01-02T00:00:00", "not a valid RFC3339 timestamp: end of string before UTC offset"),
    (
      "2017-01-02T26:00:00Z",
      "not a valid RFC3339 timestamp: hour must be between 0 and 23 inclusive"
    ),
    // An odd message, because of a quirk in the time parser of go-cty.
    // Ideally it would name "13".
    (
      "2017-13-02T00:00:00Z",
      "not a valid RFC3339 timestamp: month must be between 1 and 12 inclusive"
    ),
    (
      "2017-02-31T00:00:00Z",
      "not a valid RFC3339 timestamp: day of month must be between 1 and 28 inclusive"
    ),
    (
      #""2017-12-02T00:00:00Z""#,
      #"not a valid RFC3339 timestamp: cannot use "\"2017-12-02T00:00:00Z\"" as year"#
    ),
    // The time parser tries to parse the whole thing as a year, which gives
    // a confusing message.
    (
      "2-12-02T00:00:00Z",
      "not a valid RFC3339 timestamp: year must have exactly four digits"
    ),
    ("2000-01-01T1:12:34Z", "not a valid RFC3339 timestamp: hour must have exactly two digits"),
    ("2000-01-01T01:1:34Z", "not a valid RFC3339 timestamp: minute must have exactly two digits"),
    ("2000-01-01T01:01:1Z", "not a valid RFC3339 timestamp: second must have exactly two digits"),
    (
      "2000-01-01T00:00:00,000Z",
      "not a valid RFC3339 timestamp: the fraction of a second must start with a period"
    ),
    (
      "2000-01-01T00:00:00+24:00",
      "not a valid RFC3339 timestamp: hour of the UTC offset must be between 0 and 23 inclusive"
    ),
    (
      "2000-01-01T00:00:00+00:60",
      "not a valid RFC3339 timestamp: minute of the UTC offset must be between 0 and 59 inclusive"
    ),
  ])
func formatDateParseError(_ timestamp: String, _ wantError: String) {
  let test = FormatCase(.string(""), [], nil, wantError)
  expectFormatResult(test) {
    try CtyFunction.formatDate(.string(""), .string(timestamp))
  }
}

@Test(
  "TestFormatDate parse successes",
  arguments: [
    ("2022-03-01T00:23:45Z", "2022-03-01T00:23:45Z", "Tuesday, 01-Mar-22 00:23:45 UTC"),
    ("2022-03-01T00:23:45+00:00", "2022-03-01T00:23:45Z", "Tuesday, 01-Mar-22 00:23:45 UTC"),
    (
      "2022-03-01T00:23:45+01:00", "2022-03-01T00:23:45+01:00",
      "Tuesday, 01-Mar-22 00:23:45 +0100"
    ),
    (
      "2022-03-01T00:23:45-01:00", "2022-03-01T00:23:45-01:00",
      "Tuesday, 01-Mar-22 00:23:45 -0100"
    ),
    ("1900-01-01T00:00:00Z", "1900-01-01T00:00:00Z", "Monday, 01-Jan-00 00:00:00 UTC"),
  ])
func formatDateParseSuccess(_ input: String, _ wantRFC3339: String, _ wantRFC850: String) {
  let formats = [
    ("YYYY-MM-DD'T'hh:mm:ssZ", wantRFC3339),
    ("EEEE, DD-MMM-YY hh:mm:ss ZZZ", wantRFC850),
  ]
  for (format, want) in formats {
    let test = FormatCase(.string(format), [], .string(want))
    expectFormatResult(test) {
      try CtyFunction.formatDate(.string(format), .string(input))
    }
  }
}
