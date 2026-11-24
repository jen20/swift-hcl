// The quotes of strings in messages and descriptions, and in the bytes that
// set hashes use. The hashes decide the order of a set, so the escapes are
// part of the behavior of cty.

/// The string in double quotes, with escapes for the characters that are not
/// printable.
package func quoteString(_ string: String) -> String {
  var out = "\""
  for scalar in string.unicodeScalars {
    appendEscaped(scalar, quote: "\"", to: &out)
  }
  out += "\""
  return out
}

/// The scalar in single quotes, with an escape if it is not printable.
package func quoteScalar(_ scalar: Unicode.Scalar) -> String {
  var out = "'"
  appendEscaped(scalar, quote: "'", to: &out)
  out += "'"
  return out
}

private func appendEscaped(_ scalar: Unicode.Scalar, quote: Unicode.Scalar, to out: inout String) {
  if scalar == quote || scalar == "\\" {
    out += "\\"
    out.unicodeScalars.append(scalar)
    return
  }
  if isPrintable(scalar) {
    out.unicodeScalars.append(scalar)
    return
  }
  switch scalar {
  case "\u{07}": out += "\\a"
  case "\u{08}": out += "\\b"
  case "\u{0C}": out += "\\f"
  case "\n": out += "\\n"
  case "\r": out += "\\r"
  case "\t": out += "\\t"
  case "\u{0B}": out += "\\v"
  default:
    let value = scalar.value
    if value < 0x20 || value == 0x7F {
      out += "\\x" + hex(value, digits: 2)
    } else if value < 0x10000 {
      out += "\\u" + hex(value, digits: 4)
    } else {
      out += "\\U" + hex(value, digits: 8)
    }
  }
}

private func hex(_ value: UInt32, digits: Int) -> String {
  let text = String(value, radix: 16)
  return String(repeating: "0", count: max(0, digits - text.count)) + text
}

/// Whether the scalar is in a quoted string as it is: a letter, mark,
/// number, punctuation, symbol or the ASCII space.
package func isPrintable(_ scalar: Unicode.Scalar) -> Bool {
  let value = scalar.value
  if value <= 0xFF {
    if 0x20 <= value && value <= 0x7E { return true }
    if 0xA1 <= value && value <= 0xFF { return value != 0xAD }
    return false
  }
  switch scalar.properties.generalCategory {
  case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
    .nonspacingMark, .spacingMark, .enclosingMark,
    .decimalNumber, .letterNumber, .otherNumber,
    .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation,
    .initialPunctuation, .finalPunctuation, .otherPunctuation,
    .mathSymbol, .currencySymbol, .modifierSymbol, .otherSymbol:
    return true
  default:
    return false
  }
}
