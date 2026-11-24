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
    case (.unknown(let x), .unknown(let y)):
      // The refinements of the two values must match.
      return .decided(x == y ? .equal : .notEqual)
    case (.null, .null):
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

  /// Whether the two values have the same type and are equal, as a bool
  /// value.
  ///
  /// Two null values are equal, whatever their types. The result is
  /// unknown if it depends on unknown values, but the refinements of an
  /// unknown value can give a known result. The result has the marks of
  /// both values. If one value is null, only the marks of the values
  /// themselves count, not the marks of the values in them.
  ///
  /// Use `==` to compare the values themselves, unknown values included.
  public func isEqual(to other: CtyValue) -> CtyValue {
    if containsMarks || other.containsMarks {
      let (unmarkedValue, valueMarks) = unmarked(.recursive)
      let (unmarkedOther, otherMarks) = other.unmarked(.recursive)
      // If one value is null, only the marks at the top count. The
      // comparison with a null value does not look at nested values.
      if (isNull ? 1 : 0) + (other.isNull ? 1 : 0) == 1 {
        return unmarkedValue.isEqual(to: unmarkedOther).withMarks(
          unmarked().marks, other.unmarked().marks)
      }
      return unmarkedValue.isEqual(to: unmarkedOther).withMarks(valueMarks, otherMarks)
    }

    let rules = ThreeValuedEquality()
    if case .compare = rules.visit(self, other) {
      // The elements of the values have the types that the types of the
      // values give them, so only the values at the top need these
      // checks. Nested dynamic values make the result unknown, unless the
      // types can never conform.
      if !hasWhollyKnownType || !other.hasWhollyKnownType {
        if !type.conformanceErrors(to: other.type).isEmpty
          && !other.type.conformanceErrors(to: type).isEmpty
        {
          return .false
        }
        return CtyValue.unknown(.bool).refinedAsNotNull()
      }
      if type != other.type { return .false }
    }

    switch CtyValue.walkPairs(self, other, by: rules) {
    case .equal: return .true
    case .notEqual: return .false
    case .unknown: return CtyValue.unknown(.bool).refinedAsNotNull()
    }
  }

  /// Whether the two values are not equal: ``isEqual(to:)``, then
  /// ``not()``.
  public func isNotEqual(to other: CtyValue) -> CtyValue {
    isEqual(to: other).not()
  }
}

/// The rules of ``CtyValue/isEqual(to:)`` for two unmarked values: the
/// result is unknown if it depends on unknown values, and nulls of any
/// types are equal.
///
/// The walk visits values whose types are equal, except at the top, where
/// `equals` checks the types itself.
private struct ThreeValuedEquality: PairwiseEquality {
  var capsules: CapsuleEquality { .full }
  var sets: SetEquality { .byMembership }

  func visit(_ a: CtyValue, _ b: CtyValue) -> PairVisit {
    // Some easy cases with comparisons to null.
    if a.isNull && !b.canBeNull { return .decided(.notEqual) }
    if b.isNull && !a.canBeNull { return .decided(.notEqual) }
    // The range of an unknown value can rule out a known value.
    if a.isKnown && !b.isKnown {
      let ok = b.range.includes(a)
      if ok.isKnown && !ok.boolValue { return .decided(.notEqual) }
    } else if b.isKnown && !a.isKnown {
      let ok = a.range.includes(b)
      if ok.isKnown && !ok.boolValue { return .decided(.notEqual) }
    }

    // An unknown value that is not refined as not null can become null,
    // and nulls of any types are equal, so unknown values come first.
    switch (a.isKnown, b.isKnown) {
    case (false, false):
      return .decided(.unknown)
    case (true, false):
      // A null value waits for the unknown value. An unknown value of a
      // dynamic type compares as unknown. Otherwise, values of different
      // types are never equal.
      if a.isNull || b.type.hasDynamicTypes { return .decided(.unknown) }
      return .decided(a.type != b.type ? .notEqual : .unknown)
    case (false, true):
      if b.isNull || a.type.hasDynamicTypes { return .decided(.unknown) }
      return .decided(b.type != a.type ? .notEqual : .unknown)
    case (true, true):
      break
    }

    // Nulls are equal, whatever their types.
    if a.isNull && b.isNull { return .decided(.equal) }
    if a.isNull || b.isNull { return .decided(.notEqual) }
    return .compare(a, b)
  }

  /// The first pair that is not equal decides the result.
  func combine(_ soFar: PairEquality, _ next: PairEquality) -> PairEquality {
    soFar == .equal ? next : soFar
  }

  func isSettled(_ result: PairEquality) -> Bool {
    result != .equal
  }
}
