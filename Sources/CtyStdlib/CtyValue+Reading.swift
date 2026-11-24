// Reads of a known, non-null primitive value into an `Int`, a `Double` or a
// `String`, for the stdlib functions. The errors are path
// errors with an empty path.

import Cty

extension CtyValue {
  /// The number as an `Int`, or an error if it is not a whole number in
  /// the range of `Int`.
  func readInt() throws(CtyPathError) -> Int {
    guard let value = intValue else {
      throw CtyPathError(
        path: CtyPath(), message: "value must be a whole number, between \(Int.min) and \(Int.max)")
    }
    return value
  }

  /// The number rounded to the nearest `Double`, or an error if it is
  /// finite and out of the range of `Double`.
  func readDouble() throws(CtyPathError) -> Double {
    let (value, accuracy) = bigFloatValue.double
    // A read can lose precision, but it does not make an infinity.
    if accuracy != .exact && value.isInfinite {
      let max = CtyValue.number(Double.greatestFiniteMagnitude).numberText(.decimal, digits: 6)
      throw CtyPathError(
        path: CtyPath(), message: "value must be between -\(max) and \(max) inclusive")
    }
    return value
  }
}
