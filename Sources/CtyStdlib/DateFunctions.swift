// formatdate reads a format token of any length. Differs from go-cty,
// which stops without an error at a token longer than 64 KiB and gives
// the output so far.

import Cty

extension CtyFunction {
  /// Formats a timestamp given in RFC 3339 syntax into another timestamp
  /// in some other machine-oriented time syntax, as described in the
  /// format string.
  ///
  /// The format uses letters for the parts of the timestamp, with
  /// repetition for the length of each part. Single quotes `'` quote
  /// letters to print as they are, and two single quotes are one quote:
  ///
  /// - `YY`: the year modulo 100, zero-padded to two digits, like "06".
  /// - `YYYY`: the year with four (or more) digits, like "2006".
  /// - `M`: the month number, like "1" for January.
  /// - `MM`: the month number, zero-padded to two digits, like "01".
  /// - `MMM`: the English month name abbreviated to three letters, like
  ///   "Jan".
  /// - `MMMM`: the English month name, like "January".
  /// - `D`: the day of the month, like "2".
  /// - `DD`: the day of the month, zero-padded to two digits, like "02".
  /// - `EEE`: the English day of the week abbreviated to three letters,
  ///   like "Mon".
  /// - `EEEE`: the English day of the week, like "Monday".
  /// - `h`: the 24-hour hour, like "2".
  /// - `hh`: the 24-hour hour, zero-padded to two digits, like "02".
  /// - `H`: the 12-hour hour, like "2".
  /// - `HH`: the 12-hour hour, zero-padded to two digits, like "02".
  /// - `AA`: the AM/PM marker in uppercase, like "AM".
  /// - `aa`: the AM/PM marker in lowercase, like "am".
  /// - `m`: the minute, like "5".
  /// - `mm`: the minute, zero-padded to two digits, like "05".
  /// - `s`: the second, like "9".
  /// - `ss`: the second, zero-padded to two digits, like "09".
  /// - `ZZZZ`: the zone offset with sign and digits, like "-0800".
  /// - `ZZZZZ`: the zone offset with a colon, like "-08:00".
  /// - `Z`: like `ZZZZZ`, but "Z" for UTC.
  /// - `ZZZ`: like `ZZZZ`, but "UTC" for UTC.
  public static let formatDate = CtyFunction(
    description:
      "Formats a timestamp given in RFC 3339 syntax into another timestamp in some other machine-oriented time syntax, as described in the format string.",
    parameters: [
      .init(name: "format", type: .string),
      .init(name: "time", type: .string),
    ],
    returning: .string,
    refineResult: refineNonNull,
    implementation: { args, _ in
      let time: FixedZoneTime
      do {
        time = try FixedZoneTime(rfc3339: args[1].stringValue)
      } catch {
        throw CtyFunction.ArgumentError(index: 1, error)
      }
      var format = DateFormat.Reader(args[0].stringValue)
      var result: [UInt8] = []
      while let token = try format.next() {
        switch token {
        case .literal(let text): result += text
        case .verb(let verb): result += try verb.text(for: time).utf8
        }
      }
      return .string(String(decoding: result, as: UTF8.self))
    }
  )

  /// Adds the duration represented by the given duration string to the
  /// given RFC 3339 timestamp string, returning another RFC 3339
  /// timestamp.
  ///
  /// The duration is a sequence of numbers, each with a unit, like "1.5h"
  /// or "1h30m". The units are `ns`, `us` (or `µs`), `ms`, `s`, `m` and
  /// `h`. The first number may be negative for a negative duration, like
  /// "-2h5m". The result has no fractional seconds.
  public static let timeAdd = CtyFunction(
    description:
      "Adds the duration represented by the given duration string to the given RFC 3339 timestamp string, returning another RFC 3339 timestamp.",
    parameters: [
      .init(name: "timestamp", type: .string),
      .init(name: "duration", type: .string),
    ],
    returning: .string,
    implementation: { args, _ in
      let timestamp = try FixedZoneTime(rfc3339: args[0].stringValue)
      let duration = try parseDuration(args[1].stringValue)
      return .string(timestamp.adding(nanoseconds: duration).rfc3339)
    }
  )
}
