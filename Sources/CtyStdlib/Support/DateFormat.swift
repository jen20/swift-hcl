import Cty

/// The format of the function `formatdate`.
enum DateFormat {
  /// One part of a format.
  enum Token {
    /// Text to print as it is.
    case literal([UInt8])
    /// A letter that stands for a part of the time, with its number of
    /// repetitions.
    case verb(Verb)
  }

  struct Verb {
    let letter: Unicode.Scalar
    let count: Int
  }

  /// Reads the tokens of a format.
  struct Reader {
    private var rest: ArraySlice<UInt8>

    private static let quote = UInt8(ascii: "'")

    init(_ format: String) {
      self.rest = Array(format.utf8)[...]
    }

    /// The next token, or `nil` at the end of the format.
    mutating func next() throws(CtyFunction.ArgumentError) -> Token? {
      guard let first = rest.first else { return nil }
      if first == Self.quote {
        return .literal(try quotedText())
      }
      if first.isASCIILetter {
        let run = rest.prefix { $0 == first }
        rest = rest.dropFirst(run.count)
        return .verb(Verb(letter: Unicode.Scalar(first), count: run.count))
      }
      let text = rest.prefix { $0 != Self.quote && !$0.isASCIILetter }
      rest = rest.dropFirst(text.count)
      return .literal(Array(text))
    }

    /// Reads text between quotes, in which two quotes are one quote. Two
    /// quotes with no text between them are one quote too.
    private mutating func quotedText() throws(CtyFunction.ArgumentError) -> [UInt8] {
      rest = rest.dropFirst()
      if rest.first == Self.quote {
        rest = rest.dropFirst()
        return [Self.quote]
      }
      var text: [UInt8] = []
      while let end = rest.firstIndex(of: Self.quote) {
        text += rest[..<end]
        rest = rest[(end + 1)...]
        guard rest.first == Self.quote else { return text }
        rest = rest.dropFirst()
        text.append(Self.quote)
        // As in Go, two quotes at the end of the format also close the text.
        if rest.isEmpty { return text }
      }
      throw CtyFunction.ArgumentError(index: 0, message: "unterminated literal '")
    }
  }
}

extension DateFormat.Verb {
  /// The text of this part of the time.
  func text(for time: FixedZoneTime) throws(CtyFunction.ArgumentError) -> String {
    let (year, month, day) = time.date
    let (hour, minute, second) = time.clock
    switch letter {
    case "Y":
      switch count {
      case 2: return zeroPadded(year % 100, width: 2)
      case 4: return zeroPadded(year, width: 4)
      default: throw invalid(#"year must either be "YY" or "YYYY""#)
      }
    case "M":
      let name = FixedZoneTime.monthNames[month - 1]
      switch count {
      case 1, 2: return zeroPadded(month, width: count)
      case 3: return String(name.prefix(3))
      case 4: return name
      default: throw invalid(#"month must be "M", "MM", "MMM", or "MMMM""#)
      }
    case "D": return try number(day, "day of month")
    case "E":
      let name = FixedZoneTime.dayNames[time.weekday]
      switch count {
      case 3: return String(name.prefix(3))
      case 4: return name
      default: throw invalid(#"day of week must either be "EEE" or "EEEE""#)
      }
    case "h": return try number(hour, "24-hour")
    case "H": return try number(hour % 12 == 0 ? 12 : hour % 12, "12-hour")
    case "A", "a":
      guard count == 2 else { throw invalid("must be \"\(letter)\(letter)\"") }
      let marker = hour < 12 ? "AM" : "PM"
      return letter == "A" ? marker : marker.lowercased()
    case "m": return try number(minute, "minute")
    case "s": return try number(second, "second")
    case "Z":
      switch count {
      case 1: return time.offset == 0 ? "Z" : time.zoneText(separator: ":")
      case 3: return time.zoneText() == "+0000" ? "UTC" : time.zoneText()
      case 4: return time.zoneText()
      case 5: return time.zoneText(separator: ":")
      default: throw invalid("timezone must be Z, ZZZZ, or ZZZZZ")
      }
    default:
      throw CtyFunction.ArgumentError(index: 0, message: "invalid date format verb \(quoted)")
    }
  }

  /// The number with one digit or more, or with two digits.
  private func number(_ value: Int, _ name: String) throws(CtyFunction.ArgumentError) -> String {
    guard count <= 2 else {
      throw invalid("\(name) must either be \"\(letter)\" or \"\(letter)\(letter)\"")
    }
    return zeroPadded(value, width: count)
  }

  private var quoted: String {
    quoteString(String(repeating: Character(letter), count: count))
  }

  private func invalid(_ reason: String) -> CtyFunction.ArgumentError {
    CtyFunction.ArgumentError(
      index: 0, message: "invalid date format verb \(quoted): \(reason)")
  }
}
