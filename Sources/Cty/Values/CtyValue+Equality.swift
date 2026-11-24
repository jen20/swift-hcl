extension CtyValue: Hashable {
  /// Whether the two values have the same type and the same value.
  ///
  /// This is raw equality: two unknown values of the same type are equal,
  /// and two null values of the same type are equal. It does not follow
  /// the short-circuit rules of the cty equality operation for unknown
  /// values and the dynamic type. It suits tests better than real
  /// use.
  public static func == (lhs: CtyValue, rhs: CtyValue) -> Bool {
    guard lhs.type == rhs.type else { return false }
    return walkPairs(lhs, rhs, by: RawEquality()) == .equal
  }

  /// Hashes the type and the content of the value, without its marks.
  public func hash(into hasher: inout Hasher) {
    hasher.combine(type)
    // Two numbers are equal if they are equal integers, or if their shortest
    // texts are equal. Equal integers of different precision can have
    // different shortest texts, so the text of an integer has the digits that
    // a Double keeps. Adding zero turns -0 into 0, which is equal to it.
    let (bytes, _) = hashBytes { number in
      number.isInteger ? "\(number.double.value + 0)" : number.text(format: "g")
    }
    bytes.withUnsafeBytes { hasher.combine(bytes: $0) }
  }
}

/// The rules of raw equality: values are equal if they have the same
/// marks and the same content, unknown values included.
private struct RawEquality: PairwiseEquality {
  var capsules: CapsuleEquality { .raw }
  var sets: SetEquality { .inOrder }

  func visit(_ a: CtyValue, _ b: CtyValue) -> PairVisit {
    guard a.hasSameMarks(as: b) else { return .decided(.notEqual) }
    let a = a.unmarked().value
    let b = b.unmarked().value
    switch (a.storage, b.storage) {
    case (.unknown, .unknown), (.null, .null):
      return .decided(.equal)
    case (.unknown, _), (_, .unknown), (.null, _), (_, .null):
      return .decided(.notEqual)
    case (.compound(let x), .compound(let y)) where x === y:
      return .decided(.equal)
    default:
      return .compare(a, b)
    }
  }

  /// The first pair that is not equal decides the result.
  func combine(_ soFar: PairEquality, _ next: PairEquality) -> PairEquality {
    soFar == .equal ? next : soFar
  }

  func isSettled(_ result: PairEquality) -> Bool {
    result != .equal
  }
}

extension CtyValue {
  /// A form of the text of a number.
  public enum NumberFormat: Sendable, Hashable {
    /// Digits without an exponent, such as `1234.5`.
    case decimal

    /// Digits with an exponent, such as `1.2345e+03`.
    case scientific

    /// The form with an exponent if the exponent is less than -4 or not less
    /// than the number of digits, and else the form without one.
    case general
  }
}
