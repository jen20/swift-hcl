/// The string with newlines added so that its lines fit in the limit, in
/// code points. It breaks only at white space, so a long word can pass the
/// limit.
func wrapString(_ string: String, limit: Int) -> String {
  var out = String.UnicodeScalarView()
  var current = 0
  var word = String.UnicodeScalarView()
  var space = String.UnicodeScalarView()

  for char in string.unicodeScalars {
    if char == "\n" {
      if word.isEmpty {
        if current + space.count > limit {
          current = 0
        } else {
          current += space.count
          out.append(contentsOf: space)
        }
        space.removeAll()
      } else {
        current += space.count + word.count
        out.append(contentsOf: space)
        space.removeAll()
        out.append(contentsOf: word)
        word.removeAll()
      }
      out.append(char)
      current = 0
    } else if isUnicodeSpace(char) && char != "\u{A0}" {
      if space.isEmpty || !word.isEmpty {
        current += space.count + word.count
        out.append(contentsOf: space)
        space.removeAll()
        out.append(contentsOf: word)
        word.removeAll()
      }
      space.append(char)
    } else {
      word.append(char)
      if current + word.count + space.count > limit && word.count < limit {
        out.append("\n")
        current = 0
        space.removeAll()
      }
    }
  }

  if word.isEmpty {
    if current + space.count <= limit {
      out.append(contentsOf: space)
    }
  } else {
    out.append(contentsOf: space)
    out.append(contentsOf: word)
  }

  return String(out)
}

/// Whether the code point is white space: the Unicode White_Space
/// property.
private func isUnicodeSpace(_ scalar: Unicode.Scalar) -> Bool {
  switch scalar.value {
  case 0x09...0x0D, 0x20, 0x85, 0xA0: true
  case 0...0xFF: false
  default: scalar.properties.isWhitespace
  }
}
