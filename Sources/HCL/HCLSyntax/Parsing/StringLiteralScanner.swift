// This scanner is written by hand from a Ragel grammar:
//
//     quoted := (QuotedToken | QuotedLiteral)**;
//     unquoted := (UnquotedToken | UnquotedLiteral)**;
//
// The `**` operator prefers to go on with the current token over a start of
// a new one, so each token is as long as it can be.

extension HCLSyntax {
  /// Splits the text of a string literal into literal text and the
  /// sequences that need processing: escapes (if `quoted`), template
  /// escapes such as "$${", and newlines. The caller checks each sequence.
  static func scanStringLit(_ bytes: [UInt8], quoted: Bool) -> [ArraySlice<UInt8>] {
    var result: [ArraySlice<UInt8>] = []
    let end = bytes.count
    // `te` is the end of the last sequence, and literal text runs
    // from there to the start of the next sequence.
    var te = 0
    var p = 0
    var failed = false

    func byte(_ index: Int) -> UInt8? {
      index < end ? bytes[index] : nil
    }

    /// Appends the literal text from the end of the last sequence.
    func literal(to index: Int) {
      if te < index {
        result.append(bytes[te..<index])
      }
    }

    func hexRunEnd(_ start: Int, limit: Int) -> Int {
      var i = start
      while i < end, i - start < limit, bytes[i].hexDigitValue != nil { i += 1 }
      return i
    }

    scan: while p < end {
      let b = bytes[p]
      if !isSequenceStart(b, quoted: quoted) {
        p += 1
        continue
      }
      // The Begin action: the literal text before the sequence.
      literal(to: p)
      let tokenEnd: Int
      switch b {
      case UInt8(ascii: "$"), UInt8(ascii: "%"):
        // TemplateEscape: "$", "$$" or "$${", and the same with "%".
        if byte(p + 1) == b {
          tokenEnd = byte(p + 2) == UInt8(ascii: "{") ? p + 3 : p + 2
        } else {
          tokenEnd = p + 1
        }
      case UInt8(ascii: "\r"):
        tokenEnd = byte(p + 1) == UInt8(ascii: "\n") ? p + 2 : p + 1
      case UInt8(ascii: "\n"):
        tokenEnd = p + 1
      case UInt8(ascii: "\\") where quoted:
        // UnicodeEscape or SimpleEscape.
        switch byte(p + 1) {
        case nil:
          tokenEnd = p + 1
        case UInt8(ascii: "u"):
          tokenEnd = hexRunEnd(p + 2, limit: 4)
        case UInt8(ascii: "U"):
          tokenEnd = hexRunEnd(p + 2, limit: 8)
        case let next?:
          let continuations: Int?
          switch next {
          case 0x00...0x7F: continuations = 0
          case 0xC0...0xDF: continuations = 1
          case 0xE0...0xEF: continuations = 2
          case 0xF0...0xF7: continuations = 3
          default: continuations = nil
          }
          guard let continuations else {
            // Not a character, so the escape is the backslash alone.
            tokenEnd = p + 1
            break
          }
          // The escape has started a character, and a byte that does not
          // continue it stops the machine there.
          var i = p + 2
          while i < p + 2 + continuations {
            guard i < end else {
              p = end
              failed = true
              break scan
            }
            guard bytes[i] >= 0x80, bytes[i] <= 0xBF else {
              p = i
              failed = true
              break scan
            }
            i += 1
          }
          tokenEnd = i
        }
      default:
        preconditionFailure("not the start of a sequence")
      }
      // The End action.
      result.append(bytes[p..<tokenEnd])
      te = tokenEnd
      p = tokenEnd
    }

    // The literal text at the end. After a failure, this
    // repeats the literal text before the failed sequence.
    literal(to: p)
    if failed {
      // The machine stopped in a state that does not accept. The rest of
      // the input goes in as it is, which can be empty.
      result.append(bytes[p..<end])
    }
    return result
  }
}

private func isSequenceStart(_ b: UInt8, quoted: Bool) -> Bool {
  switch b {
  case UInt8(ascii: "$"), UInt8(ascii: "%"), UInt8(ascii: "\r"), UInt8(ascii: "\n"): true
  case UInt8(ascii: "\\"): quoted
  default: false
  }
}
