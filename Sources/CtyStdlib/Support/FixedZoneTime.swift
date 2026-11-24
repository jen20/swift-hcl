import Cty

/// An instant with nanosecond precision, in a zone with a fixed offset
/// from UTC. The calendar is the proleptic Gregorian calendar.
struct FixedZoneTime: Sendable {
  /// The seconds since 1970-01-01 00:00:00 UTC.
  private(set) var unixSeconds: Int64
  /// The nanoseconds within the second, from 0 to 999,999,999.
  private(set) var nanosecond: Int
  /// The offset of the zone, in seconds east of UTC.
  let offset: Int

  /// The time of the calendar date and clock time in the zone. The fields
  /// must be in range.
  init(
    year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int, nanosecond: Int,
    offset: Int
  ) {
    let days = Int64(daysFromCivil(year: year, month: month, day: day))
    let local = days * 86_400 + Int64(hour * 3_600 + minute * 60 + second)
    self.unixSeconds = local - Int64(offset)
    self.nanosecond = nanosecond
    self.offset = offset
  }

  /// The days since 1970-01-01 and the seconds within that day, in the
  /// zone.
  private var localDaysAndSeconds: (days: Int64, seconds: Int64) {
    let local = unixSeconds + Int64(offset)
    let days = local >= 0 ? local / 86_400 : (local - 86_399) / 86_400
    return (days, local - days * 86_400)
  }

  var date: (year: Int, month: Int, day: Int) {
    civilFromDays(Int(localDaysAndSeconds.days))
  }

  var clock: (hour: Int, minute: Int, second: Int) {
    let seconds = Int(localDaysAndSeconds.seconds)
    return (seconds / 3_600, seconds % 3_600 / 60, seconds % 60)
  }

  /// The day of the week, with Sunday as 0.
  var weekday: Int {
    // 1970-01-01 was a Thursday.
    let weekday = (localDaysAndSeconds.days + 4) % 7
    return Int(weekday < 0 ? weekday + 7 : weekday)
  }

  /// The time after the duration in nanoseconds, which can be negative.
  func adding(nanoseconds duration: Int64) -> FixedZoneTime {
    var result = self
    var seconds = duration / 1_000_000_000
    var nanosecond = self.nanosecond + Int(duration % 1_000_000_000)
    if nanosecond >= 1_000_000_000 {
      seconds += 1
      nanosecond -= 1_000_000_000
    } else if nanosecond < 0 {
      seconds -= 1
      nanosecond += 1_000_000_000
    }
    result.nanosecond = nanosecond
    let (sum, overflow) = unixSeconds.addingReportingOverflow(seconds)
    if !overflow {
      result.unixSeconds = sum
    } else {
      result.unixSeconds = seconds > 0 ? Int64.max : -Int64.max
    }
    return result
  }

  /// The sign, hours and minutes of the zone offset, as `-0700`, or with the
  /// separator between the hours and the minutes.
  func zoneText(separator: String = "") -> String {
    let minutes = (offset / 60).magnitude
    return (offset / 60 < 0 ? "-" : "+") + zeroPadded(Int(minutes / 60), width: 2) + separator
      + zeroPadded(Int(minutes % 60), width: 2)
  }

  /// The time in RFC 3339 format, without fractional seconds.
  var rfc3339: String {
    let (year, month, day) = date
    let (hour, minute, second) = clock
    let calendarDate = [
      zeroPadded(year, width: 4), zeroPadded(month, width: 2), zeroPadded(day, width: 2),
    ]
    let clockTime = [hour, minute, second].map { zeroPadded($0, width: 2) }
    return calendarDate.joined(separator: "-") + "T" + clockTime.joined(separator: ":")
      + (offset == 0 ? "Z" : zoneText(separator: ":"))
  }

  static let monthNames = [
    "January", "February", "March", "April", "May", "June", "July", "August", "September",
    "October", "November", "December",
  ]

  static let dayNames = [
    "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday",
  ]

  /// The number of days in the month of the year.
  static func daysIn(month: Int, year: Int) -> Int {
    switch month {
    case 2: (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28
    case 4, 6, 9, 11: 30
    default: 31
    }
  }
}

/// The days from 1970-01-01 to the date.
private func daysFromCivil(year: Int, month: Int, day: Int) -> Int {
  let y = month <= 2 ? year - 1 : year
  let era = (y >= 0 ? y : y - 399) / 400
  let yearOfEra = y - era * 400
  let dayOfYear = (153 * (month > 2 ? month - 3 : month + 9) + 2) / 5 + day - 1
  let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
  return era * 146_097 + dayOfEra - 719_468
}

/// The date of the day that is the days from 1970-01-01.
private func civilFromDays(_ days: Int) -> (year: Int, month: Int, day: Int) {
  let z = days + 719_468
  let era = (z >= 0 ? z : z - 146_096) / 146_097
  let dayOfEra = z - era * 146_097
  let yearOfEra =
    (dayOfEra - dayOfEra / 1_460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
  let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
  let mp = (5 * dayOfYear + 2) / 153
  let day = dayOfYear - (153 * mp + 2) / 5 + 1
  let month = mp < 10 ? mp + 3 : mp - 9
  return (yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month, day)
}

/// The decimal integer, with zeros at the start up to the number of digits.
func zeroPadded(_ value: Int, width: Int) -> String {
  let digits = String(value.magnitude)
  let padding = String(repeating: "0", count: max(width - digits.utf8.count, 0))
  return (value < 0 ? "-" : "") + padding + digits
}
