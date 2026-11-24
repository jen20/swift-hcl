// The JSON decoder of cty (JSONReader.swift) and the JSON parser of HCL
// both read single string and number tokens with these functions.

/// The functions that read one string or number token.
package enum JSONWire {
  /// An error in a token, at a place in the bytes.
  package enum Error: Swift.Error, Equatable {
    /// The input ends inside the token.
    case unexpectedEOF(at: Int)
    /// The escape sequence in the range is not valid.
    case invalidEscape(Range<Int>)
    /// The byte at the index cannot be in the token. The place is the end of
    /// the message, such as "in string".
    case invalidCharacter(at: Int, place: String)

    /// The offset that a syntax error reports for the error: after the
    /// invalid text, or at the start of the text that
    /// ends too soon.
    package var offset: Int {
      switch self {
      case .unexpectedEOF(let index): index
      case .invalidEscape(let range): range.upperBound
      case .invalidCharacter(let index, _): index + 1
      }
    }
  }

  /// The end of the number that starts at the index.
  package static func consumeNumber(_ bytes: [UInt8], from start: Int, to end: Int) throws(Error)
    -> Int
  {
    var index = start
    func digit(at index: Int) throws(Error) {
      if index == end { throw .unexpectedEOF(at: index) }
      if !bytes[index].isASCIIDigit {
        throw .invalidCharacter(at: index, place: "in numeric literal")
      }
    }
    if index < end && bytes[index] == UInt8(ascii: "-") { index += 1 }
    try digit(at: index)
    if bytes[index] == UInt8(ascii: "0") {
      index += 1
    } else {
      while index < end && bytes[index].isASCIIDigit { index += 1 }
    }
    if index < end && bytes[index] == UInt8(ascii: ".") {
      index += 1
      try digit(at: index)
      while index < end && bytes[index].isASCIIDigit { index += 1 }
    }
    if index < end && (bytes[index] == UInt8(ascii: "e") || bytes[index] == UInt8(ascii: "E")) {
      index += 1
      if index < end && (bytes[index] == UInt8(ascii: "+") || bytes[index] == UInt8(ascii: "-")) {
        index += 1
      }
      try digit(at: index)
      while index < end && bytes[index].isASCIIDigit { index += 1 }
    }
    return index
  }

  /// The end of the string that starts with the quote at the index, after
  /// its closing quote.
  package static func consumeString(_ bytes: [UInt8], from start: Int, to end: Int) throws(Error)
    -> Int
  {
    var index = start + 1
    while index < end {
      let byte = bytes[index]
      if byte < 0x80 && byte >= 0x20 && byte != UInt8(ascii: "\\") && byte != UInt8(ascii: "\"") {
        index += 1
        continue
      }
      if byte == UInt8(ascii: "\"") { return index + 1 }
      if byte == UInt8(ascii: "\\") {
        if end < index + 2 { throw .unexpectedEOF(at: index) }
        switch bytes[index + 1] {
        case UInt8(ascii: "/"), UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "b"),
          UInt8(ascii: "f"), UInt8(ascii: "n"), UInt8(ascii: "r"), UInt8(ascii: "t"):
          index += 2
        case UInt8(ascii: "u"):
          if end < index + 6 {
            if hasEscapedUTF16Prefix(bytes, in: index..<end) { throw .unexpectedEOF(at: index) }
            throw .invalidEscape(index..<end)
          }
          guard parseHex(bytes, at: index + 2, end: end) != nil else {
            throw .invalidEscape(index..<index + 6)
          }
          index += 6
        default:
          throw .invalidEscape(index..<index + 2)
        }
        continue
      }
      if byte < 0x20 { throw .invalidCharacter(at: index, place: "in string") }
      if isTruncatedScalar(bytes, at: index, end: end) { throw .unexpectedEOF(at: index) }
      // Part of a character that is not ASCII. It need not be valid.
      index += 1
    }
    throw .unexpectedEOF(at: end)
  }

  /// The text of a string token that ``consumeString(_:_:_:)`` accepted,
  /// with escapes decoded, and with invalid UTF-8 and lone surrogates
  /// replaced with U+FFFD.
  package static func unquote(_ bytes: [UInt8], in range: Range<Int>) -> String {
    var result = String.UnicodeScalarView()
    var index = range.lowerBound + 1
    let stop = range.upperBound - 1
    while index < stop {
      let byte = bytes[index]
      if byte != UInt8(ascii: "\\") {
        let (scalar, width) = decodeScalar(bytes, at: index, end: stop)
        result.append(scalar ?? "\u{FFFD}")
        index += width
        continue
      }
      let escape = bytes[index + 1]
      index += 2
      switch escape {
      case UInt8(ascii: "b"): result.append("\u{08}")
      case UInt8(ascii: "f"): result.append("\u{0C}")
      case UInt8(ascii: "n"): result.append("\n")
      case UInt8(ascii: "r"): result.append("\r")
      case UInt8(ascii: "t"): result.append("\t")
      case UInt8(ascii: "u"):
        let first = parseHex(bytes, at: index, end: stop)!
        index += 4
        if (0xD800..<0xE000).contains(first) {
          var scalar: Unicode.Scalar = "\u{FFFD}"
          if first < 0xDC00, index + 6 <= stop, bytes[index] == UInt8(ascii: "\\"),
            bytes[index + 1] == UInt8(ascii: "u"),
            let second = parseHex(bytes, at: index + 2, end: stop),
            (0xDC00..<0xE000).contains(second)
          {
            scalar = Unicode.Scalar(0x10000 + ((first - 0xD800) << 10) + (second - 0xDC00))!
            index += 6
          }
          result.append(scalar)
        } else {
          result.append(Unicode.Scalar(first)!)
        }
      default:
        // `"`, `\` and `/` stand for themselves.
        result.append(Unicode.Scalar(escape))
      }
    }
    return String(result)
  }

  private static func hasEscapedUTF16Prefix(_ bytes: [UInt8], in range: Range<Int>) -> Bool {
    for (offset, index) in range.enumerated() {
      let byte = bytes[index]
      switch offset {
      case 0 where byte != UInt8(ascii: "\\"): return false
      case 1 where byte != UInt8(ascii: "u"): return false
      case 2..<6 where byte.hexDigitValue == nil: return false
      default: continue
      }
    }
    return true
  }

  /// The four hex digits at the index, as a number.
  private static func parseHex(_ bytes: [UInt8], at index: Int, end: Int) -> UInt32? {
    guard index + 4 <= end else { return nil }
    var value: UInt32 = 0
    for offset in 0..<4 {
      guard let digit = bytes[index + offset].hexDigitValue else { return nil }
      value = value << 4 | UInt32(digit)
    }
    return value
  }
}
