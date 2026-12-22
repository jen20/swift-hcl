extension BigNumber.Float {
  /// The float as text, in the format `e`, `E`, `f`, `g` or `G`.
  ///
  /// Without a precision, the text has the smallest number of digits that
  /// identify the value uniquely at the precision of the float. The
  /// formats `b`, `p` and `x` are not supported. cty does not use them.
  package func text(format: Character, precision: Int? = nil) -> String {
    var buf = isNegative ? "-" : ""
    if isInfinite {
      if !isNegative { buf += "+" }
      return buf + "Inf"
    }

    var d = BigNumber.DecimalText()
    if kind == .finite {
      d = BigNumber.DecimalText(mantissa, shift: scale)
    }

    let shortest = precision == nil
    var prec = precision ?? 0
    if shortest {
      roundShortest(&d)
      switch format {
      case "e", "E": prec = d.digits.count - 1
      case "f": prec = Swift.max(d.digits.count - d.exponent, 0)
      case "g", "G": prec = d.digits.count
      default: break
      }
    } else {
      switch format {
      case "e", "E": d.round(toDigits: 1 + prec)
      case "f": d.round(toDigits: d.exponent + prec)
      case "g", "G":
        if prec == 0 { prec = 1 }
        d.round(toDigits: prec)
      default: break
      }
    }

    switch format {
    case "e", "E":
      return buf + scientificText(exponent: format, precision: prec, d)
    case "f":
      return buf + fixedText(precision: prec, d)
    case "g", "G":
      var eprec = prec
      if eprec > d.digits.count && d.digits.count >= d.exponent {
        eprec = d.digits.count
      }
      // %e is used if the exponent from the conversion is less than -4 or
      // greater than or equal to the precision. If precision was the
      // shortest possible, use eprec = 6 for this decision.
      if shortest {
        eprec = 6
      }
      let exp = d.exponent - 1
      if exp < -4 || exp >= eprec {
        if prec > d.digits.count {
          prec = d.digits.count
        }
        return buf + scientificText(exponent: format == "g" ? "e" : "E", precision: prec - 1, d)
      }
      if prec > d.exponent {
        prec = d.digits.count
      }
      return buf + fixedText(precision: Swift.max(prec - d.exponent, 0), d)
    default:
      // An unknown format gives `%` and the format, with no sign.
      return "%" + String(format)
    }
  }

  /// Rounds `d` to the shortest decimal that rounds back to this float at
  /// its precision.
  private func roundShortest(_ d: inout BigNumber.DecimalText) {
    // If the mantissa is zero, the number is zero; stop now.
    if d.digits.isEmpty { return }

    // Approach: All numbers in the interval [x - 1/2ulp, x + 1/2ulp]
    // (possibly exclusive) round to x for the given precision of x.
    // Compute the lower and upper bound in decimal form and find the
    // shortest decimal number d such that lower <= d <= upper.

    // 1) Compute the normalized mantissa m and its scale e for x such
    // that the lowest bit of m corresponds to 1/2 ulp for the precision of
    // x: m has one bit more than the precision.
    var m = mantissa
    let s = m.bitWidth - (precision + 1)
    if s < 0 {
      m <<= -s
    } else if s > 0 {
      m >>= s
    }
    let e = exponent - Int64(m.bitWidth)

    // 2) Compute lower bound by subtracting 1/2 ulp.
    let lower = BigNumber.DecimalText(m - 1, shift: e)

    // 3) Compute upper bound by adding 1/2 ulp.
    let upper = BigNumber.DecimalText(m + 1, shift: e)

    // The upper and lower bounds are possible outputs only if the original
    // mantissa is even, so that ToNearestEven rounding would round to the
    // original mantissa and not the neighbors.
    let inclusive = (m >> 1) & 1 == 0

    // Now find the shortest decimal number between lower and upper.
    for (i, digit) in d.digits.enumerated() {
      let l = lower.digit(at: i)
      let u = upper.digit(at: i)

      // Okay to round down (truncate) if lower has a different digit or
      // if lower is inclusive and is exactly the result of rounding down
      // (i.e., and we have reached the final digit of lower).
      let canRoundDown = l != digit || inclusive && i + 1 == lower.digits.count

      // Okay to round up if upper has a different digit and either upper
      // is inclusive or upper is bigger than the result of rounding up.
      let canRoundUp =
        digit != u
        && (inclusive || digit + 1 < u || i + 1 < upper.digits.count
          || i >= upper.digits.count && digit < UInt8(ascii: "9"))

      // If it's okay to do either, then round to the nearest one. If it's
      // okay to do only one, do it.
      switch (canRoundDown, canRoundUp) {
      case (true, true):
        d.round(toDigits: i + 1)
        return
      case (true, false):
        d.roundDown(toDigits: i + 1)
        return
      case (false, true):
        d.roundUp(toDigits: i + 1)
        return
      case (false, false):
        continue
      }
    }
  }
}

/// %e: d.ddddde±dd
private func scientificText(
  exponent format: Character, precision prec: Int, _ d: BigNumber.DecimalText
) -> String {
  var buf = [d.digits.first ?? UInt8(ascii: "0")]

  // .moredigits
  if prec > 0 {
    buf.append(UInt8(ascii: "."))
    var i = 1
    let m = Swift.min(d.digits.count, prec + 1)
    if i < m {
      buf += d.digits[i..<m]
      i = m
    }
    while i <= prec {
      buf.append(UInt8(ascii: "0"))
      i += 1
    }
  }

  // e±
  buf += format.utf8
  var exp = 0
  if !d.digits.isEmpty {
    exp = d.exponent - 1  // -1 because first digit was printed before '.'
  }
  if exp < 0 {
    buf.append(UInt8(ascii: "-"))
    exp = -exp
  } else {
    buf.append(UInt8(ascii: "+"))
  }

  // dd...d
  if exp < 10 {
    buf.append(UInt8(ascii: "0"))  // at least 2 exponent digits
  }
  return String(decoding: buf, as: UTF8.self) + String(exp)
}

/// %f: ddddddd.ddddd
private func fixedText(precision prec: Int, _ d: BigNumber.DecimalText) -> String {
  var buf: [UInt8] = []
  // integer, padded with zeros as needed
  if d.exponent > 0 {
    let m = Swift.min(d.digits.count, d.exponent)
    buf += d.digits[..<m]
    buf += repeatElement(UInt8(ascii: "0"), count: d.exponent - m)
  } else {
    buf.append(UInt8(ascii: "0"))
  }

  // fraction
  if prec > 0 {
    buf.append(UInt8(ascii: "."))
    for i in 0..<prec {
      buf.append(d.digit(at: d.exponent + i))
    }
  }
  return String(decoding: buf, as: UTF8.self)
}
