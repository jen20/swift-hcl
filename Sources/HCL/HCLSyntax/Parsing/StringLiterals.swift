import Cty

extension HCLSyntax.Parser {
  /// A quoted string that cannot have template sequences, such as a block
  /// label.
  func parseQuotedStringLiteral() -> HCLResult<(string: String, range: HCLRange)> {
    let openQuote = read()
    guard openQuote.type == .openQuote else {
      return HCLResult(
        ("", openQuote.range),
        diagnostics: [
          .error(
            "Invalid string literal",
            detail: "A quoted string is required here.",
            subject: openQuote.range)
        ])
    }

    var diagnostics = HCLDiagnostics()
    var result = ""
    var endRange: HCLRange

    tokenLoop: while true {
      let token = read()
      switch token.type {
      case .closeQuote:
        endRange = token.range
        break tokenLoop

      case .quotedLiteral:
        let (string, stringDiagnostics) = token.decodedString!.pair
        diagnostics.append(contentsOf: stringDiagnostics)
        result += string

      case .templateControl, .templateInterpolation:
        let which = token.type == .templateControl ? "%" : "$"
        diagnostics.append(
          .error(
            "Invalid string literal",
            detail:
              "Template sequences are not allowed in this string. To include a literal \(quoteString(which)), double it (as \"\(which)\(which)\") to escape it.",
            subject: token.range,
            context: openQuote.range.extended(to: token.range)))

        // A caller does not use the result after an error, but it can
        // analyze the partial tree, so a marker shows that the string had
        // something invalid in it.
        result += which + "{ ... }"

        recover(.templateSequenceEnd)  // parse on after the sequence ends

      case .endOfFile:
        diagnostics.append(
          .error(
            "Unterminated string literal",
            detail: "Unable to find the closing quote mark before the end of the file.",
            subject: token.range,
            context: openQuote.range.extended(to: token.range)))
        endRange = token.range
        break tokenLoop

      default:
        // Cannot happen if the scanner behaves.
        diagnostics.append(
          .error(
            "Invalid string literal",
            detail: "This item is not valid in a string literal.",
            subject: token.range,
            context: openQuote.range.extended(to: token.range)))
        recover(.closeQuote)
        endRange = token.range
        break tokenLoop
      }
    }

    return HCLResult(
      (result, openQuote.range.extended(to: endRange)),
      diagnostics: diagnostics)
  }
}

extension HCLSyntax.Token {
  /// The string of a quoted literal or string literal token, with its
  /// escape sequences decoded, or `nil` for a token of another type.
  ///
  /// After an error, the string can be incomplete or wrong. Each byte that
  /// is not valid UTF-8 becomes U+FFFD, because a Swift string cannot hold
  /// it.
  public var decodedString: HCLResult<String>? {
    let quoted: Bool
    switch type {
    case .quotedLiteral:
      quoted = true
    case .stringLiteral:
      quoted = false
    default:
      return nil
    }
    var diagnostics = HCLDiagnostics()

    var result: [UInt8] = []
    result.reserveCapacity(bytes.count)
    let slices = HCLSyntax.scanStringLit(Array(bytes), quoted: quoted)

    // The range moves over each slice in turn.
    var end = self.range.start

    for slice in slices where !slice.isEmpty {
      let start = end

      // Move the end of the range past the slice.
      var offset = slice.startIndex
      for length in UnicodeUtil.graphemeClusterLengths(slice) {
        switch slice[offset] {
        case UInt8(ascii: "\r"), UInt8(ascii: "\n"):
          end = end.nextLine(bytes: length)
        default:
          end = end.advanced(bytes: length, columns: 1)
        }
        offset += length
      }
      let range = HCLRange(filename: self.range.filename, start: start, end: end)

      if let resolved = HCLSyntax.resolveEscape(slice, quoted: quoted, range, &diagnostics) {
        result.append(contentsOf: resolved)
      } else {
        // The slice is literal text.
        result.append(contentsOf: slice)
      }
    }

    return HCLResult(String(decoding: result, as: UTF8.self), diagnostics: diagnostics)
  }
}

extension HCLSyntax {
  /// The bytes of the escape sequence in the slice, or `nil` if the slice
  /// is literal text. An invalid sequence adds an error.
  fileprivate static func resolveEscape(
    _ slice: ArraySlice<UInt8>, quoted: Bool, _ range: HCLRange,
    _ diagnostics: inout HCLDiagnostics
  ) -> [UInt8]? {
    let bytes = Array(slice)
    switch bytes[0] {
    case UInt8(ascii: "\\"):
      // Outside quotes, a slice can still start with a backslash, and it is
      // literal text.
      guard quoted else { return nil }
      guard bytes.count >= 2 else {
        diagnostics.append(
          .error(
            "Invalid escape sequence",
            detail: "Backslash must be followed by an escape sequence selector character.",
            subject: range))
        return nil
      }

      switch bytes[1] {
      case UInt8(ascii: "n"):
        return [UInt8(ascii: "\n")]
      case UInt8(ascii: "r"):
        return [UInt8(ascii: "\r")]
      case UInt8(ascii: "t"):
        return [UInt8(ascii: "\t")]
      case UInt8(ascii: "\""):
        return [UInt8(ascii: "\"")]
      case UInt8(ascii: "\\"):
        return [UInt8(ascii: "\\")]
      case UInt8(ascii: "u"), UInt8(ascii: "U"):
        if bytes[1] == UInt8(ascii: "u") && bytes.count != 6 {
          diagnostics.append(
            .error(
              "Invalid escape sequence",
              detail: "The \\u escape sequence must be followed by four hexadecimal digits.",
              subject: range))
          return nil
        } else if bytes[1] == UInt8(ascii: "U") && bytes.count != 10 {
          diagnostics.append(
            .error(
              "Invalid escape sequence",
              detail: "The \\U escape sequence must be followed by eight hexadecimal digits.",
              subject: range))
          return nil
        }

        // The scanner only matches hexadecimal digits here.
        let number = UInt32(String(decoding: bytes[2...], as: UTF8.self), radix: 16)!
        guard let scalar = Unicode.Scalar(number) else {
          var hex = String(number, radix: 16)
          if hex.count < 4 {
            hex = String(repeating: "0", count: 4 - hex.count) + hex
          }
          diagnostics.append(
            .error(
              "Invalid escape sequence",
              detail: "Cannot encode character U+\(hex) in UTF-8.",
              subject: range))
          return nil
        }
        return Array(String(Character(scalar)).utf8)

      default:
        diagnostics.append(
          .error(
            "Invalid escape sequence",
            detail:
              "The symbol \(quoteString(String(decoding: bytes[1...], as: UTF8.self))) is not a valid escape sequence selector.",
            subject: range))
        return Array(bytes[1...])
      }

    case UInt8(ascii: "$"), UInt8(ascii: "%"):
      // Not the length of an escape sequence, so it is literal.
      guard bytes.count == 3 else { return nil }
      if bytes[1] == bytes[0] && bytes[2] == UInt8(ascii: "{") {
        return [bytes[0], UInt8(ascii: "{")]
      }
      return nil

    default:
      return nil
    }
  }
}
