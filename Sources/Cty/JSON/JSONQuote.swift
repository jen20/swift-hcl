/// Appends the string as a JSON string, as cty writes it.
///
/// This escapes `"` and `\`, writes `\b`, `\f`, `\n`, `\r` and `\t` as short
/// escapes and the other control characters as `\u00XX`. It also escapes
/// `<`, `>`, `&`, U+2028 and U+2029, so that the JSON is safe in HTML and
/// in JavaScript.
func jsonAppendQuoted(_ string: String, to out: inout [UInt8]) {
  out.append(UInt8(ascii: "\""))
  for scalar in string.unicodeScalars {
    switch scalar {
    case "\"": out.append(contentsOf: #"\""#.utf8)
    case "\\": out.append(contentsOf: #"\\"#.utf8)
    case "\u{08}": out.append(contentsOf: #"\b"#.utf8)
    case "\u{0C}": out.append(contentsOf: #"\f"#.utf8)
    case "\n": out.append(contentsOf: #"\n"#.utf8)
    case "\r": out.append(contentsOf: #"\r"#.utf8)
    case "\t": out.append(contentsOf: #"\t"#.utf8)
    case "<", ">", "&", "\u{2028}", "\u{2029}":
      appendUnicodeEscape(scalar.value, to: &out)
    default:
      if scalar.value < 0x20 {
        appendUnicodeEscape(scalar.value, to: &out)
      } else {
        out.append(contentsOf: String(scalar).utf8)
      }
    }
  }
  out.append(UInt8(ascii: "\""))
}

private func appendUnicodeEscape(_ value: UInt32, to out: inout [UInt8]) {
  let hex = Array("0123456789abcdef".utf8)
  out.append(contentsOf: #"\u"#.utf8)
  for shift in stride(from: 12, through: 0, by: -4) {
    out.append(hex[Int((value >> UInt32(shift)) & 0xF)])
  }
}
