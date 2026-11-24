extension HCLJSON {
  /// The type of a JSON token.
  enum TokenType: Hashable, Sendable {
    case openBrace
    case closeBrace
    case openBracket
    case closeBracket
    case comma
    case colon
    case keyword
    case string
    case number
    case endOfFile
    case invalid
    /// Only to remind the user of the JSON syntax.
    case equals
  }

  /// A token of JSON source.
  struct Token: Hashable, Sendable {
    var type: TokenType
    var bytes: ArraySlice<UInt8>
    var range: HCLRange
  }

  /// The tokens of the JSON source in order, ending with an EOF token.
  ///
  /// The scanner only marks the slices of the source as tokens of each
  /// type. It is lax about keywords, strings and numbers: it takes in the
  /// extra bytes that the user presumably meant to be part of the token,
  /// so that the parser can give better diagnostics.
  static func scan(_ source: [UInt8], filename: String, start: HCLPosition) -> [Token] {
    var tokens: [Token] = []
    var index = source.startIndex
    var position = start

    func range(_ start: HCLPosition, _ end: HCLPosition) -> HCLRange {
      HCLRange(filename: filename, start: start, end: end)
    }

    while true {
      skipWhitespace(source, &index, &position)
      guard index < source.endIndex else {
        tokens.append(Token(type: .endOfFile, bytes: [], range: range(position, position)))
        return tokens
      }

      let tokenStart = position
      let startIndex = index
      let first = source[index]
      let type: TokenType
      switch first {
      case UInt8(ascii: "{"): type = .openBrace
      case UInt8(ascii: "}"): type = .closeBrace
      case UInt8(ascii: "["): type = .openBracket
      case UInt8(ascii: "]"): type = .closeBracket
      case UInt8(ascii: ","): type = .comma
      case UInt8(ascii: ":"): type = .colon
      case UInt8(ascii: "="): type = .equals
      case UInt8(ascii: "\""):
        scanString(source, &index, &position)
        tokens.append(
          Token(
            type: .string, bytes: source[startIndex..<index], range: range(tokenStart, position)))
        continue
      case _ where byteCanStartNumber(first):
        while index < source.endIndex, isNumberByte(source[index]) {
          index += 1
          position = position.advanced(bytes: 1, columns: 1)
        }
        tokens.append(
          Token(
            type: .number, bytes: source[startIndex..<index], range: range(tokenStart, position)))
        continue
      case _ where isAlphabetical(first):
        while index < source.endIndex,
          isAlphabetical(source[index]) || source[index] == UInt8(ascii: "_")
        {
          index += 1
          position = position.advanced(bytes: 1, columns: 1)
        }
        tokens.append(
          Token(
            type: .keyword, bytes: source[startIndex..<index], range: range(tokenStart, position)))
        continue
      default:
        let end = position.advanced(bytes: 1, columns: 1)
        tokens.append(
          Token(type: .invalid, bytes: source[index..<(index + 1)], range: range(tokenStart, end)))
        // The parser does not go past an invalid token, so the scanner
        // stops here with an EOF token, as the parser expects.
        tokens.append(Token(type: .endOfFile, bytes: [], range: range(end, end)))
        return tokens
      }
      index += 1
      position = position.advanced(bytes: 1, columns: 1)
      tokens.append(
        Token(type: type, bytes: source[startIndex..<index], range: range(tokenStart, position)))
    }
  }

  /// Whether the byte can start a number token. The scanner is a little
  /// more tolerant than JSON, because the parser checks numbers. It does
  /// not allow `e` or `E`, so that they start an invalid keyword, which
  /// gives a clearer message.
  private static func byteCanStartNumber(_ byte: UInt8) -> Bool {
    switch byte {
    case UInt8(ascii: "-"), UInt8(ascii: "+"), UInt8(ascii: "."),
      UInt8(ascii: "0")...UInt8(ascii: "9"):
      true
    default: false
    }
  }

  /// Whether the byte can be in a number token. The parser checks the
  /// order.
  private static func isNumberByte(_ byte: UInt8) -> Bool {
    byteCanStartNumber(byte) || byte == UInt8(ascii: "e") || byte == UInt8(ascii: "E")
  }

  /// Advances over a string token. The scanner looks at escapes only to
  /// find the closing quote: the parser checks them. An unterminated
  /// string is a token whose last byte is not a quote.
  private static func scanString(
    _ source: [UInt8], _ index: inout Int, _ position: inout HCLPosition
  ) {
    // Skip the opening quote.
    index += 1
    position = position.advanced(bytes: 1, columns: 1)
    var escaping = false
    while index < source.endIndex {
      let byte = source[index]
      if byte == UInt8(ascii: "\\") {
        escaping.toggle()
        index += 1
        position = position.advanced(bytes: 1, columns: 1)
      } else if byte == UInt8(ascii: "\"") {
        index += 1
        position = position.advanced(bytes: 1, columns: 1)
        if !escaping { return }
        escaping = false
      } else if byte < 32 {
        return
      } else {
        // Each grapheme cluster is one column.
        let advance = firstClusterLength(source, from: index)
        index += advance
        position = position.advanced(bytes: advance, columns: 1)
        escaping = false
      }
    }
  }

  /// The length of the grapheme cluster at the index, which is not at a
  /// byte that ends a cluster. A quote or a backslash always ends the
  /// cluster before it, because a character such as U+0600 otherwise joins
  /// with it and hides the end of the string. This function reads a growing
  /// window of the source, so that the scan of a long string takes linear
  /// time.
  private static func firstClusterLength(_ source: [UInt8], from index: Int) -> Int {
    var window = 32
    while true {
      let cap = index + window
      var end = index
      while end < source.endIndex, end < cap, !endsCluster(source[end]) { end += 1 }
      let length = UnicodeUtil.graphemeClusterLengths(source[index..<end]).first ?? 1
      // The cluster cannot grow if the window stops at such a byte or
      // at the end of the source, or if the cluster ends more than 4 bytes
      // (one UTF-8 character) before the end of the window.
      if end < cap || index + length < end - 4 { return length }
      window *= 2
    }
  }

  /// Whether the byte ends the grapheme cluster before it in a string: a
  /// control byte, a quote or a backslash.
  private static func endsCluster(_ byte: UInt8) -> Bool {
    byte < 32 || byte == UInt8(ascii: "\"") || byte == UInt8(ascii: "\\")
  }

  /// Advances over spaces, tabs, carriage returns and newlines. A tab is
  /// two columns. A carriage return takes no column, because a newline
  /// presumably comes after it.
  private static func skipWhitespace(
    _ source: [UInt8], _ index: inout Int, _ position: inout HCLPosition
  ) {
    while index < source.endIndex {
      switch source[index] {
      case UInt8(ascii: " "):
        position = position.advanced(bytes: 1, columns: 1)
      case UInt8(ascii: "\n"):
        position = position.nextLine(bytes: 1)
      case UInt8(ascii: "\r"):
        position = position.advanced(bytes: 1, columns: 0)
      case UInt8(ascii: "\t"):
        position = position.advanced(bytes: 1, columns: 2)
      default:
        return
      }
      index += 1
    }
  }

  private static func isAlphabetical(_ byte: UInt8) -> Bool {
    (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte)
      || (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte)
  }
}
