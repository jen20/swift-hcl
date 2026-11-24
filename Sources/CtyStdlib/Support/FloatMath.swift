// The cty functions pow and log give the results of Go's math.Pow and
// math.Log, bit for bit, as the pure Go versions compute them.
// The C library functions round in other ways. For example, Go
// math.Pow(1.1, 10) is 2.593742460100002, and the C pow gives
// 2.5937424601000023.
//
// Go uses assembly for Exp on amd64 and arm64 and for Log on amd64, and
// its compiler can fuse a multiply and an add on arm64. Those can change
// the last bit of a Go result that depends on Exp or Log, that is, Log, and
// Pow with an exponent that is not a whole number. Pow with a whole
// exponent uses only multiplication and is the same on every platform.
//
// The algorithms of Log and Exp, their constants and their methods are from
// FreeBSD's /usr/src/lib/msun/src/e_log.c and e_exp.c, which came with
// these notices:
//
// ====================================================
// Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
//
// Developed at SunPro, a Sun Microsystems, Inc. business.
// Permission to use, copy, modify, and distribute this
// software is freely granted, provided that this notice
// is preserved.
// ====================================================
//
// ====================================================
// Copyright (C) 2004 by Sun Microsystems, Inc. All rights reserved.
//
// Permission to use, copy, modify, and distribute this
// software is freely granted, provided that this notice
// is preserved.
// ====================================================

/// The math functions that the cty functions use, with the results of Go's
/// math package.
enum FloatMath {
  private static let mask: UInt64 = 0x7FF
  private static let shift: UInt64 = 64 - 11 - 1
  private static let bias = 1023

  static func pow(_ x: Double, _ y: Double) -> Double {
    if y == 0 || x == 1 { return 1 }
    if y == 1 { return x }
    if x.isNaN || y.isNaN { return .nan }
    if x == 0 {
      let isNegative = x.sign == .minus && isOddInt(y)
      if y < 0 { return isNegative ? -.infinity : .infinity }
      return isNegative ? x : 0
    }
    if y.isInfinite {
      if x == -1 { return 1 }
      return (Swift.abs(x) < 1) == (y > 0) ? 0 : .infinity
    }
    if x.isInfinite {
      if x < 0 { return pow(1 / x, -y) }  // Pow(-0, -y)
      return y < 0 ? 0 : .infinity
    }
    if y == 0.5 { return x.squareRoot() }
    if y == -0.5 { return 1 / x.squareRoot() }

    var (yi, yf) = modf(Swift.abs(y))
    if yf != 0 && x < 0 { return .nan }
    if yi >= 0x1p63 {
      // yi is a large even int that will lead to overflow (or underflow
      // to 0) for all x except -1 (x == 1 was handled earlier).
      if x == -1 { return 1 }
      if (Swift.abs(x) < 1) == (y > 0) { return 0 }
      return .infinity
    }

    // ans = a1 * 2**ae (= 1 for now).
    var a1 = 1.0
    var ae = 0

    // ans *= x**yf
    if yf != 0 {
      if yf > 0.5 {
        yf -= 1
        yi += 1
      }
      a1 = exp(yf * log(x))
    }

    // ans *= x**yi, by repeated squaring and multiplying by the bits of
    // yi.
    var (x1, xe) = frexp(x)
    var i = Int64(yi)
    while i != 0 {
      if xe < -1 << 12 || 1 << 12 < xe {
        // Catastrophic overflow; let Ldexp handle it.
        ae += xe
        break
      }
      if i & 1 == 1 {
        a1 *= x1
        ae += xe
      }
      x1 *= x1
      xe <<= 1
      if x1 < 0.5 {
        x1 += x1
        xe -= 1
      }
      i >>= 1
    }

    // ans = a1 * 2**ae; if y < 0 { ans = 1 / ans }, but in the opposite
    // order.
    if y < 0 {
      a1 = 1 / a1
      ae = -ae
    }
    return ldexp(a1, ae)
  }

  private static func isOddInt(_ x: Double) -> Bool {
    if Swift.abs(x) >= 0x1p53 { return false }
    let (xi, xf) = modf(x)
    return xf == 0 && Int64(xi) & 1 == 1
  }

  static func log(_ x: Double) -> Double {
    let ln2Hi = 6.93147180369123816490e-01  // 3fe62e42 fee00000
    let ln2Lo = 1.90821492927058770002e-10  // 3dea39ef 35793c76
    let l1 = 6.666666666666735130e-01  // 3FE55555 55555593
    let l2 = 3.999999999940941908e-01  // 3FD99999 9997FA04
    let l3 = 2.857142874366239149e-01  // 3FD24924 94229359
    let l4 = 2.222219843214978396e-01  // 3FCC71C5 1D8E78AF
    let l5 = 1.818357216161805012e-01  // 3FC74664 96CB03DE
    let l6 = 1.531383769920937332e-01  // 3FC39A09 D078C69F
    let l7 = 1.479819860511658591e-01  // 3FC2F112 DF3E5244

    if x.isNaN || x == .infinity { return x }
    if x < 0 { return .nan }
    if x == 0 { return -.infinity }

    // Reduce.
    var (f1, ki) = frexp(x)
    if f1 < 2.0.squareRoot() / 2 {
      f1 *= 2
      ki -= 1
    }
    let f = f1 - 1
    let k = Double(ki)

    // Compute.
    let s = f / (2 + f)
    let s2 = s * s
    let s4 = s2 * s2
    let t1 = s2 * (l1 + s4 * (l3 + s4 * (l5 + s4 * l7)))
    let t2 = s4 * (l2 + s4 * (l4 + s4 * l6))
    let r = t1 + t2
    let hfsq = 0.5 * f * f
    return k * ln2Hi - ((hfsq - (s * (hfsq + r) + k * ln2Lo)) - f)
  }

  static func exp(_ x: Double) -> Double {
    let ln2Hi = 6.93147180369123816490e-01
    let ln2Lo = 1.90821492927058770002e-10
    let log2e = 1.44269504088896338700e+00
    let overflow = 7.09782712893383973096e+02
    let underflow = -7.45133219101941108420e+02
    let nearZero = 0x1p-28  // 2**-28

    if x.isNaN { return x }
    if x > overflow { return .infinity }  // handles case where x is +∞
    if x < underflow { return 0 }  // handles case where x is -∞
    if -nearZero < x && x < nearZero { return 1 + x }

    // Reduce; computed as r = hi - lo for extra precision.
    var k = 0
    if x < 0 {
      k = Int(log2e * x - 0.5)
    } else if x > 0 {
      k = Int(log2e * x + 0.5)
    }
    let hi = x - Double(k) * ln2Hi
    let lo = Double(k) * ln2Lo

    // Compute.
    return expmulti(hi, lo, k)
  }

  /// Returns e**r × 2**k, where r = hi - lo and |r| ≤ ln(2)/2.
  private static func expmulti(_ hi: Double, _ lo: Double, _ k: Int) -> Double {
    let p1 = 1.66666666666666657415e-01  // 0x3FC55555; 0x55555555
    let p2 = -2.77777777770155933842e-03  // 0xBF66C16C; 0x16BEBD93
    let p3 = 6.61375632143793436117e-05  // 0x3F11566A; 0xAF25DE2C
    let p4 = -1.65339022054652515390e-06  // 0xBEBBBD41; 0xC5D26BF1
    let p5 = 4.13813679705723846039e-08  // 0x3E663769; 0x72BEA4D0

    let r = hi - lo
    let t = r * r
    let c = r - t * (p1 + t * (p2 + t * (p3 + t * (p4 + t * p5))))
    let y = 1 - ((lo - (r * c) / (2 - c)) - hi)
    return ldexp(y, k)
  }

  /// The whole part and the part after the point.
  static func modf(_ f: Double) -> (integer: Double, fractional: Double) {
    let integer = f.rounded(.towardZero)
    return (integer, Double(signOf: f, magnitudeOf: f - integer))
  }

  /// The fraction, from 0.5 up to but not including 1, and the exponent of
  /// 2 whose product is the number.
  static func frexp(_ x: Double) -> (fraction: Double, exponent: Int) {
    guard x.isNormal || x.isSubnormal else { return (x, 0) }
    return (Double(sign: x.sign, exponent: -1, significand: x.significand), Int(x.exponent) + 1)
  }

  /// The fraction multiplied by a power of 2, rounded once. The initializer
  /// `Double(sign:exponent:significand:)` and `scalbn` can round a subnormal
  /// result twice.
  static func ldexp(_ fraction: Double, _ exp: Int) -> Double {
    // Correctly return -0.
    if fraction == 0 || fraction.isInfinite || fraction.isNaN { return fraction }
    let (frac, e) = normalize(fraction)
    var exp = exp + e
    var x = frac.bitPattern
    exp += Int((x >> shift) & mask) - bias
    if exp < -1075 { return Double(signOf: frac, magnitudeOf: 0) }  // underflow
    if exp > 1023 { return frac < 0 ? -.infinity : .infinity }  // overflow
    var m = 1.0
    if exp < -1022 {  // denormal
      exp += 53
      m = 0x1p-53  // 2**-53
    }
    x &= ~(mask << shift)
    x |= UInt64(exp + bias) << shift
    return m * Double(bitPattern: x)
  }

  /// Returns a normal number y and an exponent such that x = y × 2**exp.
  private static func normalize(_ x: Double) -> (Double, Int) {
    let smallestNormal = 2.2250738585072014e-308  // 2**-1022
    if Swift.abs(x) < smallestNormal { return (x * 0x1p52, -52) }
    return (x, 0)
  }
}
