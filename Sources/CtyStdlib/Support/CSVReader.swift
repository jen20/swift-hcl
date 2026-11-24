// Only what the cty function csvdecode uses: a reader of a string with
// the default options. The comma is ",", there are no comments, quotes
// are strict, and leading space is kept. A parse error has the line and
// the error, which are all that csvdecode reports.

struct CSVReader {
  struct ParseError: Error {
    /// The line where the error occurred.
    var line: Int
    /// The error kind.
    var error: Kind

    enum Kind: String {
      case bareQuote = #"bare " in non-quoted-field"#
      case quote = #"extraneous or missing " in quoted-field"#
      case fieldCount = "wrong number of fields"
    }
  }

  /// The number of fields of each record. If it is positive, each record
  /// must have that many fields. If it is zero, the first record sets it.
  var fieldsPerRecord = 0

  private let input: [UInt8]
  private var offset = 0
  private var lineNumber = 0

  private static let comma = UInt8(ascii: ",")
  private static let quote = UInt8(ascii: "\"")
  private static let newline = UInt8(ascii: "\n")
  private static let carriageReturn = UInt8(ascii: "\r")

  init(_ string: String) {
    input = Array(string.utf8)
  }

  /// The next line, with "\r\n" at its end turned into "\n", or `nil` at
  /// the end of the input. Each call counts a line, even at the end.
  private mutating func readLine() -> ArraySlice<UInt8>? {
    lineNumber += 1
    guard offset < input.count else { return nil }
    let end = input[offset...].firstIndex(of: Self.newline).map { $0 + 1 } ?? input.count
    var line = input[offset..<end]
    offset = end
    // Only the last line can have no "\n". A "\r" at its end is dropped.
    if line.last == Self.carriageReturn {
      line = line.dropLast()
    }
    if line.count >= 2 && line[line.endIndex - 2] == Self.carriageReturn
      && line.last == Self.newline
    {
      line = line.dropLast(2) + [Self.newline]
    }
    return line
  }

  /// The length of the "\n" at the end of the bytes: 1 or 0.
  private static func lengthNL(_ bytes: ArraySlice<UInt8>) -> Int {
    bytes.last == newline ? 1 : 0
  }

  /// The next record, or `nil` at the end of the input.
  mutating func read() throws(ParseError) -> [String]? {
    var line: ArraySlice<UInt8>
    repeat {
      guard let next = readLine() else { return nil }
      line = next
    } while line.count == Self.lengthNL(line)  // Skip empty lines.

    let recordLine = lineNumber
    // The line of the current field, for the error of a field with quotes
    // that the input ends in.
    var fieldLine = lineNumber
    var record: [UInt8] = []
    var fieldEnds: [Int] = []

    parseField: while true {
      if line.first != Self.quote {
        // A field without quotes.
        let comma = line.firstIndex(of: Self.comma)
        let field = line[..<(comma ?? (line.endIndex - Self.lengthNL(line)))]
        if field.contains(Self.quote) {
          throw ParseError(line: lineNumber, error: .bareQuote)
        }
        record += field
        fieldEnds.append(record.count)
        guard let comma else { break parseField }
        line = line[(comma + 1)...]
        continue parseField
      }

      // A field with quotes.
      line = line.dropFirst()
      while true {
        if let quote = line.firstIndex(of: Self.quote) {
          record += line[..<quote]
          line = line[(quote + 1)...]
          switch line.first {
          case Self.quote:
            // A quote in a field with quotes.
            record.append(Self.quote)
            line = line.dropFirst()
          case Self.comma:
            // The end of the field, before another.
            line = line.dropFirst()
            fieldEnds.append(record.count)
            continue parseField
          case _ where Self.lengthNL(line) == line.count:
            // The end of the record.
            fieldEnds.append(record.count)
            break parseField
          default:
            // Another character after a quote.
            throw ParseError(line: lineNumber, error: .quote)
          }
        } else if !line.isEmpty {
          // The field goes on to the next line.
          record += line
          line = readLine() ?? []
          if !line.isEmpty {
            fieldLine += 1
          }
        } else {
          // The input ends inside the field.
          throw ParseError(line: fieldLine, error: .quote)
        }
      }
    }

    var fields: [String] = []
    var start = 0
    for end in fieldEnds {
      fields.append(String(decoding: record[start..<end], as: UTF8.self))
      start = end
    }

    if fieldsPerRecord > 0 {
      if fields.count != fieldsPerRecord {
        throw ParseError(line: recordLine, error: .fieldCount)
      }
    } else if fieldsPerRecord == 0 {
      fieldsPerRecord = fields.count
    }
    return fields
  }
}
