// Tests of formatdate, timeadd and the RFC 3339 parser. The wanted results
// come from Go 1.27 with go-cty v1.19.0.

import Cty
import CtyStdlib
import Testing

private let formatDateCases: [(String, String, ReferenceResult)] = [
  (
    "Y", "2006-01-02T15:04:05Z",
    .error("invalid date format verb \"Y\": year must either be \"YY\" or \"YYYY\"")
  ),
  (
    "YYY", "2006-01-02T15:04:05Z",
    .error("invalid date format verb \"YYY\": year must either be \"YY\" or \"YYYY\"")
  ),
  (
    "MMMMM", "2006-01-02T15:04:05Z",
    .error("invalid date format verb \"MMMMM\": month must be \"M\", \"MM\", \"MMM\", or \"MMMM\"")
  ),
  (
    "DDD", "2006-01-02T15:04:05Z",
    .error("invalid date format verb \"DDD\": day of month must either be \"D\" or \"DD\"")
  ),
  (
    "EEEEE", "2006-01-02T15:04:05Z",
    .error("invalid date format verb \"EEEEE\": day of week must either be \"EEE\" or \"EEEE\"")
  ),
  (
    "E", "2006-01-02T15:04:05Z",
    .error("invalid date format verb \"E\": day of week must either be \"EEE\" or \"EEEE\"")
  ),
  (
    "EE", "2006-01-02T15:04:05Z",
    .error("invalid date format verb \"EE\": day of week must either be \"EEE\" or \"EEEE\"")
  ),
  (
    "hhh", "2006-01-02T15:04:05Z",
    .error("invalid date format verb \"hhh\": 24-hour must either be \"h\" or \"hh\"")
  ),
  (
    "HHH", "2006-01-02T15:04:05Z",
    .error("invalid date format verb \"HHH\": 12-hour must either be \"H\" or \"HH\"")
  ),
  (
    "mmm", "2006-01-02T15:04:05Z",
    .error("invalid date format verb \"mmm\": minute must either be \"m\" or \"mm\"")
  ),
  (
    "sss", "2006-01-02T15:04:05Z",
    .error("invalid date format verb \"sss\": second must either be \"s\" or \"ss\"")
  ),
  (
    "ZZ", "2006-01-02T15:04:05Z",
    .error("invalid date format verb \"ZZ\": timezone must be Z, ZZZZ, or ZZZZZ")
  ),
  (
    "ZZZZZZ", "2006-01-02T15:04:05Z",
    .error("invalid date format verb \"ZZZZZZ\": timezone must be Z, ZZZZ, or ZZZZZ")
  ),
  ("x", "2006-01-02T15:04:05Z", .error("invalid date format verb \"x\"")),
  ("AAA", "2006-01-02T15:04:05Z", .error("invalid date format verb \"AAA\": must be \"AA\"")),
  ("''", "2006-01-02T15:04:05Z", .ok("'")),
  ("'a''b'", "2006-01-02T15:04:05Z", .ok("a'b")),
  ("'a''", "2006-01-02T15:04:05Z", .ok("a'")),
  ("a'b'c", "2006-01-02T15:04:05Z", .error("invalid date format verb \"a\": must be \"aa\"")),
  ("'abc''", "2006-01-02T15:04:05Z", .ok("abc'")),
  ("''''", "2006-01-02T15:04:05Z", .ok("''")),
  ("'''", "2006-01-02T15:04:05Z", .error("unterminated literal '")),
  ("M D h H m s", "2006-01-02T15:04:05Z", .ok("1 2 15 3 4 5")),
  (
    "é'é'éY", "2006-01-02T15:04:05Z",
    .error("invalid date format verb \"Y\": year must either be \"YY\" or \"YYYY\"")
  ),
  ("Q", "2006-01-02T15:04:05Z", .error("invalid date format verb \"Q\"")),
  ("YY-M-D", "2006-01-02T15:04:05Z", .ok("06-1-2")),
  ("Z ZZZ ZZZZ ZZZZZ", "2006-01-02T15:04:05Z", .ok("Z UTC +0000 +00:00")),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T00:30:00.123456789-08:00",
    .ok(
      "2006 06 January Jan 01 1 02 2 Monday Mon 00 0 12 12 AM am 30 30 00 0 -08:00 -0800 -0800 -08:00"
    )
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T12:00:00+05:30",
    .ok(
      "2006 06 January Jan 01 1 02 2 Monday Mon 12 12 12 12 PM pm 00 0 00 0 +05:30 +0530 +0530 +05:30"
    )
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "0000-01-01T00:00:00Z",
    .ok("0000 00 January Jan 01 1 01 1 Saturday Sat 00 0 12 12 AM am 00 0 00 0 Z UTC +0000 +00:00")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "9999-12-31T23:59:59Z",
    .ok(
      "9999 99 December Dec 12 12 31 31 Friday Fri 23 23 11 11 PM pm 59 59 59 59 Z UTC +0000 +00:00"
    )
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2000-02-29T23:59:59-00:00",
    .ok(
      "2000 00 February Feb 02 2 29 29 Tuesday Tue 23 23 11 11 PM pm 59 59 59 59 Z UTC +0000 +00:00"
    )
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2024-07-04T09:08:07+14:00",
    .ok(
      "2024 24 July Jul 07 7 04 4 Thursday Thu 09 9 09 9 AM am 08 8 07 7 +14:00 +1400 +1400 +14:00")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "1969-12-31T23:59:59.5Z",
    .ok(
      "1969 69 December Dec 12 12 31 31 Wednesday Wed 23 23 11 11 PM pm 59 59 59 59 Z UTC +0000 +00:00"
    )
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05Zjunk",
    .error("not a valid RFC3339 timestamp: unexpected \"junk\" after the UTC offset")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05.Z",
    .error("not a valid RFC3339 timestamp: cannot use \".Z\" as UTC offset")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05.123",
    .error("not a valid RFC3339 timestamp: end of string before UTC offset")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05+0100",
    .error("not a valid RFC3339 timestamp: found \"00\" where \":\" is expected")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05+01:0x",
    .error("not a valid RFC3339 timestamp: minute of the UTC offset must have exactly two digits")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "1900-02-29T00:00:00Z",
    .error("not a valid RFC3339 timestamp: day of month must be between 1 and 28 inclusive")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:60Z",
    .error("not a valid RFC3339 timestamp: second must be between 0 and 59 inclusive")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:60:00Z",
    .error("not a valid RFC3339 timestamp: minute must be between 0 and 59 inclusive")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-00-02T15:04:05Z",
    .error("not a valid RFC3339 timestamp: month must be between 1 and 12 inclusive")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-00T15:04:05Z",
    .error("not a valid RFC3339 timestamp: day of month must be between 1 and 31 inclusive")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-1-02T15:04:05Z",
    .error("not a valid RFC3339 timestamp: month must have exactly two digits")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "20061-01-02T15:04:05Z",
    .error("not a valid RFC3339 timestamp: found \"1-01-02T15:04:05Z\" where \"-\" is expected")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05 Z",
    .error("not a valid RFC3339 timestamp: cannot use \" Z\" as UTC offset")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05+01:00é",
    .error("not a valid RFC3339 timestamp: unexpected \"é\" after the UTC offset")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "２００６-01-02T15:04:05Z",
    .error("not a valid RFC3339 timestamp: cannot use \"２００６-01-02T15:04:05Z\" as year")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05,5+01:00",
    .error("not a valid RFC3339 timestamp: the fraction of a second must start with a period")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T24:00:00Z",
    .error("not a valid RFC3339 timestamp: hour must be between 0 and 23 inclusive")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05+25:00",
    .error(
      "not a valid RFC3339 timestamp: hour of the UTC offset must be between 0 and 23 inclusive")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05+01:61",
    .error(
      "not a valid RFC3339 timestamp: minute of the UTC offset must be between 0 and 59 inclusive")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05-23:59",
    .ok(
      "2006 06 January Jan 01 1 02 2 Monday Mon 15 15 03 3 PM pm 04 4 05 5 -23:59 -2359 -2359 -23:59"
    )
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05.1234567891234Z",
    .ok("2006 06 January Jan 01 1 02 2 Monday Mon 15 15 03 3 PM pm 04 4 05 5 Z UTC +0000 +00:00")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02 15:04:05Z",
    .error("not a valid RFC3339 timestamp: missing required time introducer 'T'")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-0215:04:05Z",
    .error("not a valid RFC3339 timestamp: missing required time introducer 'T'")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15-04-05Z",
    .error("not a valid RFC3339 timestamp: found \"-04-05Z\" where \":\" is expected")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05z", .error("not a valid RFC3339 timestamp: cannot use \"z\" as UTC offset")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05+01",
    .error("not a valid RFC3339 timestamp: end of string where \":\" is expected")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05+1:00",
    .error("not a valid RFC3339 timestamp: hour of the UTC offset must have exactly two digits")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "-006-01-02T15:04:05Z",
    .error("not a valid RFC3339 timestamp: cannot use \"-006-01-02T15:04:05Z\" as year")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T1", .error("not a valid RFC3339 timestamp: hour must have exactly two digits")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:", .error("not a valid RFC3339 timestamp: end of string before minute")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:5",
    .error("not a valid RFC3339 timestamp: second must have exactly two digits")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05.", .error("not a valid RFC3339 timestamp: cannot use \".\" as UTC offset")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T5:04:05+24:00",
    .error("not a valid RFC3339 timestamp: hour must have exactly two digits")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05,1",
    .error("not a valid RFC3339 timestamp: the fraction of a second must start with a period")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05Z ",
    .error("not a valid RFC3339 timestamp: unexpected \" \" after the UTC offset")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-02T15:04:05+00:00:00",
    .error("not a valid RFC3339 timestamp: unexpected \":00\" after the UTC offset")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-02-30T15:04:05Z",
    .error("not a valid RFC3339 timestamp: day of month must be between 1 and 28 inclusive")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-13-02T15:04:05Z",
    .error("not a valid RFC3339 timestamp: month must be between 1 and 12 inclusive")
  ),
  (
    "YYYY YY MMMM MMM MM M DD D EEEE EEE hh h HH H AA aa mm m ss s Z ZZZ ZZZZ ZZZZZ",
    "2006-01-32T15:04:05Z",
    .error("not a valid RFC3339 timestamp: day of month must be between 1 and 31 inclusive")
  ),
]

@Test("formatdate gives the results of go-cty", arguments: formatDateCases)
func formatDateGivesTheReferenceResults(
  _ format: String, _ timestamp: String, _ want: ReferenceResult
) {
  #expect(
    referenceResult { try CtyFunction.formatDate(.string(format), .string(timestamp)) } == want)
}

private let timeAddCases: [(String, String, ReferenceResult)] = [
  ("2017-11-22T00:00:00Z", "1h", .ok("2017-11-22T01:00:00Z")),
  ("2017-11-22T00:00:00Z", "-1.5h", .ok("2017-11-21T22:30:00Z")),
  ("2017-11-22T00:00:00Z", "+90m", .ok("2017-11-22T01:30:00Z")),
  ("2017-11-22T00:00:00Z", "1h30m15.5s", .ok("2017-11-22T01:30:15Z")),
  ("2017-11-22T00:00:00Z", "0", .ok("2017-11-22T00:00:00Z")),
  ("2017-11-22T00:00:00Z", "-0", .ok("2017-11-22T00:00:00Z")),
  ("2017-11-22T00:00:00Z", "+0", .ok("2017-11-22T00:00:00Z")),
  ("2017-11-22T00:00:00Z", "", .error("invalid duration \"\"")),
  ("2017-11-22T00:00:00Z", "1", .error("missing unit in duration \"1\"")),
  ("2017-11-22T00:00:00Z", "1x", .error("unknown unit \"x\" in duration \"1x\"")),
  ("2017-11-22T00:00:00Z", "1µs", .ok("2017-11-22T00:00:00Z")),
  ("2017-11-22T00:00:00Z", "1μs", .ok("2017-11-22T00:00:00Z")),
  ("2017-11-22T00:00:00Z", ".5s", .ok("2017-11-22T00:00:00Z")),
  ("2017-11-22T00:00:00Z", "1.s", .ok("2017-11-22T00:00:01Z")),
  ("2017-11-22T00:00:00Z", ".", .error("invalid duration \".\"")),
  ("2017-11-22T00:00:00Z", "-.s", .error("invalid duration \"-.s\"")),
  ("2017-11-22T00:00:00Z", "9999999999h", .error("invalid duration \"9999999999h\"")),
  ("2017-11-22T00:00:00Z", "2562047h", .ok("2310-03-03T23:00:00Z")),
  ("2017-11-22T00:00:00Z", "2562048h", .error("invalid duration \"2562048h\"")),
  ("2017-11-22T00:00:00Z", "9223372036854775807ns", .ok("2310-03-03T23:47:16Z")),
  (
    "2017-11-22T00:00:00Z", "9223372036854775808ns",
    .error("invalid duration \"9223372036854775808ns\"")
  ),
  ("2017-11-22T00:00:00Z", "-9223372036854775808ns", .ok("1725-08-13T00:12:43Z")),
  (
    "2017-11-22T00:00:00Z", "-9223372036854775809ns",
    .error("invalid duration \"-9223372036854775809ns\"")
  ),
  (
    "2017-11-22T00:00:00Z", "1é",
    .error("unknown unit \"é\" in duration \"1é\"")
  ),
  ("2017-11-22T00:00:00Z", "1\"s", .error("unknown unit \"\\\"s\" in duration \"1\\\"s\"")),
  ("2017-11-22T00:00:00Z", "1h-1m", .error("unknown unit \"h-\" in duration \"1h-1m\"")),
  ("2017-11-22T00:00:00Z", "0.1ns", .ok("2017-11-22T00:00:00Z")),
  ("2017-11-22T00:00:00Z", "1.0000000000000000000001h", .ok("2017-11-22T01:00:00Z")),
  ("2017-11-22T00:00:00Z", "00000000000000000000000001s", .ok("2017-11-22T00:00:01Z")),
  (
    "2017-11-22T00:00:00Z", "123456789012345678901234567890ns",
    .error("invalid duration \"123456789012345678901234567890ns\"")
  ),
  ("2017-11-22T00:00:00Z", "1H", .error("unknown unit \"H\" in duration \"1H\"")),
  ("2017-11-22T00:00:00Z", "-", .error("invalid duration \"-\"")),
  ("2017-11-22T00:00:00Z", "+", .error("invalid duration \"+\"")),
  (
    "2017-11-22T00:00:00Z", "1\u{1}s",
    .error("unknown unit \"\\x01s\" in duration \"1\\x01s\"")
  ),
  ("2017-11-22T00:00:00Z", "1hh", .error("unknown unit \"hh\" in duration \"1hh\"")),
  ("2017-11-22T00:00:00Z", "1h 1m", .error("unknown unit \"h \" in duration \"1h 1m\"")),
  ("2017-11-22T00:00:00Z", "1.5.5s", .error("missing unit in duration \"1.5.5s\"")),
  ("2017-11-22T00:00:00Z", "0.333333333333333333333h", .ok("2017-11-22T00:20:00Z")),
  ("2017-11-22T00:00:00Z", "2562047.788015215h", .ok("2310-03-03T23:47:16Z")),
  (
    "2017-11-22T00:00:00Z", "2562047.7880152156h",
    .error("invalid duration \"2562047.7880152156h\"")
  ),
  ("9999-12-31T23:59:59Z", "2562047h", .ok("10292-04-10T22:59:59Z")),
  ("0000-01-01T00:00:00Z", "-2562047h", .ok("-0293-09-22T01:00:00Z")),
  ("2017-01-01T00:00:00.999999999+05:30", "1ns", .ok("2017-01-01T00:00:01+05:30")),
  ("2017-01-01T00:00:00.5+05:30", "-1ns", .ok("2017-01-01T00:00:00+05:30")),
  ("2017-01-01T00:00:00+00:00", "1s", .ok("2017-01-01T00:00:01Z")),
  ("2017-01-01T00:00:00-00:01", "1s", .ok("2017-01-01T00:00:01-00:01")),
  ("2017-03-01T00:00:00Z", "-24h", .ok("2017-02-28T00:00:00Z")),
  ("2016-03-01T00:00:00Z", "-24h", .ok("2016-02-29T00:00:00Z")),
  (
    "2017-11-22T00:00:00", "1h",
    .error("not a valid RFC3339 timestamp: end of string before UTC offset")
  ),
  ("2017-11-22T00:00:00Z", "1x", .error("unknown unit \"x\" in duration \"1x\"")),
]

@Test("timeadd gives the results of go-cty", arguments: timeAddCases)
func timeAddGivesTheReferenceResults(
  _ timestamp: String, _ duration: String, _ want: ReferenceResult
) {
  #expect(
    referenceResult { try CtyFunction.timeAdd(.string(timestamp), .string(duration)) } == want)
}

@Test func formatDateErrorsNameTheArgument() throws {
  let formatError = #expect(throws: CtyFunction.ArgumentError.self) {
    try CtyFunction.formatDate(.string("Y"), .string("2006-01-02T15:04:05Z"))
  }
  #expect(formatError?.index == 0)
  let timeError = #expect(throws: CtyFunction.ArgumentError.self) {
    try CtyFunction.formatDate(.string("YYYY"), .string("2006"))
  }
  #expect(timeError?.index == 1)
}

@Test func timeAddOfAnUnknownIsUnknown() throws {
  // timeadd does not refine its result as not null.
  #expect(
    try CtyFunction.timeAdd(.unknown(.string), .string("1h")) == CtyValue.unknown(.string))
}
