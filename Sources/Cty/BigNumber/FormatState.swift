extension BigNumber {
  /// The flags, the width and the precision of one fmt verb.
  package struct FormatState: Sendable {
    /// The `+` flag.
    package var plus = false
    /// The `-` flag.
    package var minus = false
    /// The `#` flag.
    package var sharp = false
    /// The ` ` flag.
    package var space = false
    /// The `0` flag.
    package var zero = false
    /// The width, or `nil` if the verb has none.
    package var width: Int?
    /// The precision, or `nil` if the verb has none.
    package var precision: Int?

    package init() {}
  }
}

extension BigNumber.Float {
  /// The float as fmt.Sprintf writes it for the verb `e`, `E`, `f`, `F`,
  /// `g`, `G` or `v`.
  package func formatted(_ verb: Character, _ state: BigNumber.FormatState) -> String {
    // Without a precision, 'e' and 'f' have 6 digits, and 'g' has as many as
    // the number needs.
    var precision: Int? = state.precision ?? 6
    var format = verb
    switch verb {
    case "e", "E", "f":
      break
    case "F":
      // text(format:precision:) doesn't support 'F'; handle like 'f'
      format = "f"
    case "v", "g", "G":
      if verb == "v" { format = "g" }
      precision = state.precision
    default:
      return "%!\(verb)(*big.Float=\(text(format: "g", precision: 10)))"
    }
    var buf = Substring(text(format: format, precision: precision))

    var sign = ""
    switch buf.first {
    case "-":
      sign = "-"
      buf = buf.dropFirst()
    case "+":
      // +Inf
      sign = state.space ? " " : "+"
      buf = buf.dropFirst()
    default:
      if state.plus {
        sign = "+"
      } else if state.space {
        sign = " "
      }
    }

    var padding = 0
    if let width = state.width, width > sign.utf8.count + buf.utf8.count {
      padding = width - sign.utf8.count - buf.utf8.count
    }

    if state.zero && !isInfinite {
      // 0-padding on left
      return sign + String(repeating: "0", count: padding) + buf
    }
    if state.minus {
      // padding on right
      return sign + buf + String(repeating: " ", count: padding)
    }
    // padding on left
    return String(repeating: " ", count: padding) + sign + buf
  }
}

extension BigNumber.Integer {
  /// The integer as fmt.Sprintf writes it for the verb `b`, `o`, `O`, `d`,
  /// `s`, `v`, `x` or `X`.
  package func formatted(_ verb: Character, _ state: BigNumber.FormatState) -> String {
    let base: Int
    switch verb {
    case "b": base = 2
    case "o", "O": base = 8
    case "d", "s", "v": base = 10
    case "x", "X": base = 16
    default:
      // unknown format
      return "%!\(verb)(big.Int=\(isNegative ? "-" : "")\(magnitude.text(base: 10)))"
    }

    var sign = ""
    if isNegative {
      sign = "-"
    } else if state.plus {  // supersedes ' ' when both specified
      sign = "+"
    } else if state.space {
      sign = " "
    }

    // determine prefix characters for indicating output base
    var prefix = ""
    if state.sharp {
      switch verb {
      case "b": prefix = "0b"
      case "o": prefix = "0"
      case "x": prefix = "0x"
      case "X": prefix = "0X"
      default: break
      }
    }
    if verb == "O" {
      prefix = "0o"
    }

    let digits = magnitude.text(base: base, uppercase: verb == "X")

    // number of characters for the three classes of number padding
    var left = 0  // space characters to left of digits for right justification ("%8d")
    var zeros = 0  // zero characters as left-most digits ("%.8d")
    var right = 0  // space characters to right of digits for left justification ("%-8d")

    // determine number padding from precision: the least number of digits to output
    if let precision = state.precision {
      if digits.utf8.count < precision {
        zeros = precision - digits.utf8.count  // count of zero padding
      } else if digits == "0" && precision == 0 {
        return ""  // print nothing if zero value (x == 0) and zero precision ("." or ".0")
      }
    }

    // determine field pad from width: the least number of characters to output
    let length = sign.utf8.count + prefix.utf8.count + zeros + digits.utf8.count
    if let width = state.width, length < width {
      let d = width - length
      if state.minus {
        // pad on the right with spaces; supersedes '0' when both specified
        right = d
      } else if state.zero && state.precision == nil {
        // pad with zeros unless precision also specified
        zeros = d
      } else {
        // pad on the left with spaces
        left = d
      }
    }

    // print number as [left pad][sign][prefix][zero pad][digits][right pad]
    return String(repeating: " ", count: left) + sign + prefix
      + String(repeating: "0", count: zeros) + digits + String(repeating: " ", count: right)
  }
}
