import Cty

/// The template tokens of a template and its range.
struct TemplateParts {
  var tokens: [TemplateToken]
  var range: HCLRange
}

/// An atom of the template language. The parser first turns the raw tokens
/// into template tokens, and then makes a syntax tree from them.
enum TemplateToken {
  case literal(String, HCLRange)
  case interpolation(any HCLSyntax.Expression, HCLRange)
  case `if`(any HCLSyntax.Expression, HCLRange)
  case `for`(
    keyVariable: String?, valueVariable: String, collection: any HCLSyntax.Expression, HCLRange)
  case endControl(TemplateEndControl, HCLRange)
  case end(HCLRange)
}

enum TemplateEndControl {
  case endIf
  case `else`
  case endFor

  var name: String {
    switch self {
    case .endIf: "endif"
    case .else: "else"
    case .endFor: "endfor"
    }
  }
}

extension TemplateParts {
  /// Removes the leading space that all of the lines have, as a flush
  /// heredoc does.
  mutating func removeCommonIndentation() {
    /// The literals that start a line, by index.
    var lineStarts: [Int] = []
    /// The width of the indentation of each line that is not blank.
    var widths: [Int] = []
    var startsLine = true
    for (index, token) in tokens.enumerated() {
      if startsLine {
        startsLine = false
        switch token {
        case .literal(let value, _):
          let trimmed = trimmingLeadingSpace(value)
          // A literal of only spaces that ends with a newline is a blank
          // line, which does not count for the common width.
          if !trimmed.isEmpty || value.utf8.last != UInt8(ascii: "\n") {
            let spaces = value.utf8.prefix(value.utf8.count - trimmed.utf8.count)
            widths.append(UnicodeUtil.graphemeCount(spaces))
            lineStarts.append(index)
          }
        case .end:
          break
        default:
          widths.append(0)
        }
      }
      // The check is of the last byte, because Swift reads "\r\n" as one
      // Character, so hasSuffix("\n") is false for a CRLF line.
      if case .literal(let value, _) = token, value.utf8.last == UInt8(ascii: "\n") {
        startsLine = true
      }
    }

    guard let commonWidth = widths.min(), commonWidth > 0 else { return }
    for index in lineStarts {
      guard case .literal(let value, let range) = tokens[index] else { continue }
      // The width is in characters, not bytes, so the split point comes
      // from the grapheme clusters.
      let bytes = Array(value.utf8)
      let spaceByteCount =
        UnicodeUtil.graphemeClusterLengths(bytes).prefix(commonWidth).reduce(0, +)
      tokens[index] = .literal(
        String(decoding: bytes[spaceByteCount...], as: UTF8.self),
        HCLRange(
          filename: range.filename,
          start: range.start.advanced(bytes: spaceByteCount, columns: commonWidth),
          end: range.end))
    }
  }

  /// Joins each run of string literals into one literal. It must come
  /// after any trimming of white space.
  mutating func mergeAdjacentLiterals() {
    var merged: [TemplateToken] = []
    merged.reserveCapacity(tokens.count)
    for token in tokens {
      if case .literal(let value, let range) = token,
        case .literal(let previousValue, let previousRange) = merged.last
      {
        merged[merged.count - 1] = .literal(
          previousValue + value,
          HCLRange(filename: previousRange.filename, start: previousRange.start, end: range.end))
      } else {
        merged.append(token)
      }
    }
    tokens = merged
  }
}

/// Whether the scalar is white space: the Unicode White_Space property.
private func isSpace(_ scalar: Unicode.Scalar) -> Bool {
  scalar.properties.isWhitespace
}

/// The string without the white space at its start.
func trimmingLeadingSpace(_ string: String) -> String {
  String(string.unicodeScalars.drop(while: isSpace))
}

/// The string without the white space at its end.
func trimmingTrailingSpace(_ string: String) -> String {
  var scalars = Substring(string).unicodeScalars
  while let last = scalars.last, isSpace(last) {
    scalars.removeLast()
  }
  return String(scalars)
}
