import Cty

/// One formatting sequence of a format string, such as `%-5.2f`.
struct FormatVerb {
  /// The text of the whole sequence.
  var text: String

  /// The byte offset of the sequence in the format string.
  var offset: Int

  /// The number of the argument to format. The first argument has the
  /// number 1.
  var argumentNumber: Int64

  /// The letter that selects the kind of formatting.
  var mode: Character

  /// The flags, the width and the precision.
  var options: BigNumber.FormatState

  /// Whether the width or the precision is too large to format a number.
  var isTooLargeForNumbers: Bool
}

/// A reader of the parts of a format string.
///
/// It reads this grammar:
///
/// ```
/// format    = (literal | "%%" | verb)* ;
/// verb      = "%" flag* number? ("." digit*)? ("[" number "]")? letter ;
/// flag      = "0" | "#" | "-" | "+" | " " ;
/// number    = nonzero-digit digit* ;
/// ```
struct FormatScanner {
  /// One part of a format string.
  enum Part {
    case literal(ArraySlice<UInt8>)
    case verb(FormatVerb)
  }

  private let bytes: [UInt8]
  private var position = 0
  private var nextArgument: Int64 = 1

  init(_ format: String) {
    bytes = Array(format.utf8)
  }

  /// Reads the next part, or gives `nil` at the end.
  mutating func next() throws(CtyError) -> Part? {
    guard let first = current else { return nil }
    let start = position
    guard first == UInt8(ascii: "%") else {
      position = bytes[start...].firstIndex(of: UInt8(ascii: "%")) ?? bytes.endIndex
      return .literal(bytes[start..<position])
    }
    position += 1
    if try requiredByte() == UInt8(ascii: "%") {
      position += 1
      return .literal(bytes[start..<(start + 1)])
    }

    var options = scanFlags()
    var isTooLarge = false
    // The flag 0 comes first, so a width never starts with zero.
    if let byte = current, byte.isASCIIDigit {
      options.width = Int(clamping: scanNumber(isTooLarge: &isTooLarge))
    }
    if try requiredByte() == UInt8(ascii: ".") {
      position += 1
      options.precision = Int(clamping: scanNumber(isTooLarge: &isTooLarge))
    }
    var argument = nextArgument
    if try requiredByte() == UInt8(ascii: "[") {
      argument = try scanArgumentNumber()
    }
    let mode = try requiredByte()
    guard mode.isASCIILetter else { throw unrecognizedCharacter() }
    position += 1

    nextArgument = argument &+ 1
    return .verb(
      FormatVerb(
        text: String(decoding: bytes[start..<position], as: UTF8.self), offset: start,
        argumentNumber: argument, mode: Character(Unicode.Scalar(mode)), options: options,
        isTooLargeForNumbers: isTooLarge))
  }

  private var current: UInt8? {
    position < bytes.endIndex ? bytes[position] : nil
  }

  /// The current byte. It throws at the end, because the format cannot end
  /// inside a verb.
  private func requiredByte() throws(CtyError) -> UInt8 {
    guard let current else {
      throw CtyError("invalid format string starting at offset \(position)")
    }
    return current
  }

  private func unrecognizedCharacter() -> CtyError {
    // The whole character helps the user more than its first byte.
    let scalar = String(decoding: bytes[position...], as: UTF8.self).unicodeScalars.first!
    return CtyError("unrecognized format character \(quoteScalar(scalar)) at offset \(position)")
  }

  private mutating func scanFlags() -> BigNumber.FormatState {
    var options = BigNumber.FormatState()
    while let byte = current {
      switch byte {
      case UInt8(ascii: "0"): options.zero = true
      case UInt8(ascii: "#"): options.sharp = true
      case UInt8(ascii: "-"): options.minus = true
      case UInt8(ascii: "+"): options.plus = true
      case UInt8(ascii: " "): options.space = true
      default: return options
      }
      position += 1
    }
    return options
  }

  /// Reads decimal digits, which can be none. The number wraps around on
  /// overflow. It has 64 bits, so that it wraps in the same way on each
  /// platform.
  private mutating func scanNumber(isTooLarge: inout Bool) -> Int64 {
    var number: Int64 = 0
    while let byte = current, byte.isASCIIDigit {
      // The formatting of numbers stops at this limit, and that of strings
      // does not.
      if number > 1_000_000 { isTooLarge = true }
      number = 10 &* number &+ Int64(byte - UInt8(ascii: "0"))
      position += 1
    }
    return number
  }

  /// Reads an argument number between brackets.
  private mutating func scanArgumentNumber() throws(CtyError) -> Int64 {
    position += 1
    let first = try requiredByte()
    guard first.isASCIIDigit, first != UInt8(ascii: "0") else { throw unrecognizedCharacter() }
    var isTooLarge = false
    let number = scanNumber(isTooLarge: &isTooLarge)
    guard try requiredByte() == UInt8(ascii: "]") else { throw unrecognizedCharacter() }
    position += 1
    return number
  }
}
