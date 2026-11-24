extension CtyValue {
  /// This value with refinements: facts that limit the range of its content.
  ///
  /// ```swift
  /// let port = CtyValue.unknown(.number).refined {
  ///   $0.excludeNull()
  ///   $0.limitNumber(from: .inclusive(1), to: .inclusive(65535))
  /// }
  /// ```
  ///
  /// For an unknown value, refinements narrow the set of possible values it
  /// represents, so that later operations can sometimes give a known
  /// result. The refinements that the value already has stay.
  ///
  /// For a known value, refinements act as assertions: a refinement that the
  /// value does not meet stops the program. Apply the same refinements to an
  /// unknown placeholder and to its final value to make sure that the two
  /// agree.
  ///
  /// The result has the marks of the value. If the refinements leave only
  /// one value, or give more detail, the result can be known: a value that
  /// must be null is the null value of its type, a number whose inclusive
  /// bounds are equal is that number, and a collection that is not null with
  /// a length of zero is empty. A list that is not null with a known length
  /// is a known list of unknown elements, and so is a set of length one.
  ///
  /// ``dynamic`` has no refinements: it ignores them, and the result is
  /// ``dynamic`` with the marks of the value.
  public func refined<E: Error>(
    _ refine: (inout CtyRefinements) throws(E) -> Void
  ) throws(E) -> CtyValue {
    var refinements = CtyRefinements(of: self)
    try refine(&refinements)
    return refinements.refinedValue
  }

  /// This value with the fact that it is not null: the most common
  /// refinement.
  ///
  /// - Precondition: The value is not null.
  public func refinedAsNotNull() -> CtyValue {
    refined { $0.excludeNull() }
  }
}

/// The refinements of a value, which the closure of
/// ``CtyValue/refined(_:)`` changes.
///
/// Each method adds a fact about the value. A fact that does not apply to
/// the type of the value, or that contradicts the value or an earlier fact,
/// stops the program. A fact that says less than an earlier one adds
/// nothing.
public struct CtyRefinements: Sendable {
  /// The value to refine, without its marks.
  let original: CtyValue
  /// The marks of the value to refine.
  let marks: CtyValueMarks
  /// The refinements so far, or `nil` if the type of the value supports
  /// none.
  var draft: Refinement?

  package init(of value: CtyValue) {
    let (value, marks) = value.unmarked()
    self.marks = marks
    self.original = value
    if case .unknown(let unknown) = value.storage, let refinement = unknown.refinement {
      // Start from the existing refinements of the value.
      draft = refinement
      return
    }

    let type = value.type
    if type == .dynamic && !value.isKnown {
      // This is the dynamic value. It must stay a singleton, so every
      // refinement of it is ignored.
      draft = nil
    } else if type == .string {
      draft = Refinement(.string(prefix: ""))
    } else if type == .number {
      draft = Refinement(.number(Refinement.NumberBounds()))
    } else if type.isCollectionType {
      // A collection can never have a negative length.
      draft = Refinement(.collection(minLength: 0, maxLength: Int.max))
    } else if type == .bool || type.isObjectType || type.isTupleType || type.isCapsuleType {
      // Other known types track only whether the value is null.
      draft = Refinement(.nullable)
    } else if type == .dynamic && value.isNull {
      // A null value of unknown type can only be refined as null.
      draft = Refinement(.nullable, isNull: .true)
    } else {
      // Other types do not support refinements, so every refinement stops
      // the program.
      draft = nil
    }
  }

  /// The refinements accumulated so far, if the value supports refinement.
  /// Accessing this on a value whose type does not support refinements
  /// triggers a precondition failure. For ``CtyValue/dynamic``, it returns
  /// `nil` and the caller ignores the refinement.
  private var refineable: Refinement? {
    if original == .dynamic { return nil }
    guard let draft else {
      preconditionFailure("cannot refine a \(original.type) value")
    }
    return draft
  }

  /// Says that the value is not null.
  ///
  /// It is valid for values of type number, bool and string, and of
  /// collection, object, tuple and capsule types.
  public mutating func excludeNull() {
    guard var draft = refineable else { return }
    precondition(!(original.isKnown && original.isNull), "refining null value as non-null")
    precondition(draft.isNull != .true, "refining null value as non-null")
    draft.isNull = .false
    self.draft = draft
  }

  /// Says that the value is null.
  ///
  /// It is valid for the same types as ``excludeNull()``. There is only one
  /// null value of each type, so the refined value is known. This
  /// refinement exists because a ``CtyValueRange`` can say that a value is
  /// null.
  public mutating func requireNull() {
    guard var draft = refineable else { return }
    precondition(!(original.isKnown && !original.isNull), "refining non-null value as null")
    precondition(draft.isNull != .false, "refining non-null value as null")
    draft.isNull = .true
    self.draft = draft
  }

  /// Limits a number to the values between the bounds.
  ///
  /// A bound that is an unknown number adds nothing.
  ///
  /// - Precondition: The bounds are numbers that are not null.
  public mutating func limitNumber(
    from lower: CtyValueRange.Bound = .unbounded, to upper: CtyValueRange.Bound = .unbounded
  ) {
    switch lower {
    case .unbounded: break
    case .inclusive(let value): limitNumber(above: value, inclusive: true)
    case .exclusive(let value): limitNumber(above: value, inclusive: false)
    }
    switch upper {
    case .unbounded: break
    case .inclusive(let value): limitNumber(below: value, inclusive: true)
    case .exclusive(let value): limitNumber(below: value, inclusive: false)
    }
  }

  private mutating func limitNumber(above min: CtyValue, inclusive: Bool) {
    guard var draft = refineable else { return }
    guard case .number(var bounds) = draft.kind else {
      preconditionFailure(
        "cannot refine numeric bounds for a \(original.type) value")
    }
    if !min.isKnown { return }
    precondition(!min.isNull, "number range lower bound must not be null")

    if inclusive {
      let gt = min.isGreater(than: original)
      precondition(
        !(gt.isKnown && gt.boolValue),
        "refining \(original) to be >= \(min)")
    } else {
      let gt = min.isGreaterThanOrEqual(to: original)
      precondition(
        !(gt.isKnown && gt.boolValue),
        "refining \(original) to be > \(min)")
    }

    if let current = bounds.min {
      let ok =
        inclusive && !bounds.minInclusive
        ? min.isGreater(than: current) : min.isGreaterThanOrEqual(to: current)
      // The existing refinement is more constrained.
      if ok.isKnown && !ok.boolValue { return }
    }

    if !min.isIdentical(to: .negativeInfinity) {
      bounds.min = min
      bounds.minInclusive = inclusive
    }
    bounds.assertConsistent()
    draft.kind = .number(bounds)
    self.draft = draft
  }

  private mutating func limitNumber(below max: CtyValue, inclusive: Bool) {
    guard var draft = refineable else { return }
    guard case .number(var bounds) = draft.kind else {
      preconditionFailure(
        "cannot refine numeric bounds for a \(original.type) value")
    }
    if !max.isKnown { return }
    precondition(!max.isNull, "number range upper bound must not be null")

    if inclusive {
      let lt = max.isLess(than: original)
      precondition(
        !(lt.isKnown && lt.boolValue),
        "refining \(original) to be <= \(max)")
    } else {
      let lt = max.isLessThanOrEqual(to: original)
      precondition(
        !(lt.isKnown && lt.boolValue),
        "refining \(original) to be < \(max)")
    }

    if let current = bounds.max {
      let ok =
        inclusive && !bounds.maxInclusive
        ? max.isLess(than: current) : max.isLessThanOrEqual(to: current)
      // The existing refinement is more constrained.
      if ok.isKnown && !ok.boolValue { return }
    }

    if !max.isIdentical(to: .positiveInfinity) {
      bounds.max = max
      bounds.maxInclusive = inclusive
    }
    bounds.assertConsistent()
    draft.kind = .number(bounds)
    self.draft = draft
  }

  /// Limits the length of a collection to a range with a lower bound.
  public mutating func limitLength(to range: PartialRangeFrom<Int>) {
    let min = range.lowerBound
    guard var draft = refineable else { return }
    guard case .collection(let minLength, let maxLength) = draft.kind else {
      preconditionFailure(
        "cannot refine collection length bounds for a \(original.type) value")
    }

    if original.isKnown {
      let realLength = original.length
      let gt = CtyValue.number(min).isGreater(than: realLength)
      precondition(
        !(gt.isKnown && gt.boolValue),
        "refining collection of length \(realLength) with lower bound \(min)")
    }

    // The existing refinement is more constrained.
    if minLength > min { return }

    precondition(
      maxLength >= min,
      "collection length upper bound \(maxLength) is less than lower bound \(min)")
    draft.kind = .collection(minLength: min, maxLength: maxLength)
    self.draft = draft
  }

  /// Limits the length of a collection to a range with an upper bound.
  public mutating func limitLength(to range: PartialRangeThrough<Int>) {
    let max = range.upperBound
    guard var draft = refineable else { return }
    guard case .collection(let minLength, let maxLength) = draft.kind else {
      preconditionFailure(
        "cannot refine collection length bounds for a \(original.type) value")
    }

    if original.isKnown {
      let realLength = original.length
      let lt = CtyValue.number(max).isLess(than: realLength)
      precondition(
        !(lt.isKnown && lt.boolValue),
        "refining collection of length \(realLength) with upper bound \(max)")
    }

    // The existing refinement is more constrained.
    if maxLength < max { return }

    precondition(
      max >= minLength,
      "collection length upper bound \(max) is less than lower bound \(minLength)")
    draft.kind = .collection(minLength: minLength, maxLength: max)
    self.draft = draft
  }

  /// Limits the length of a collection to a range.
  public mutating func limitLength(to range: ClosedRange<Int>) {
    limitLength(to: range.lowerBound...)
    limitLength(to: ...range.upperBound)
  }

  /// Limits the length of a collection to exactly the given length.
  ///
  /// A collection whose length bounds are equal can become a known value.
  /// A length of zero always gives a known value. Refine a set with this
  /// only if its elements are known to be unique. If some can turn out to
  /// be equal, give a range.
  public mutating func limitLength(to length: Int) {
    limitLength(to: length...length)
  }

  /// Says that a string starts with the prefix.
  ///
  /// The prefix is normalized as ``CtyValue/string(_:)`` normalizes a
  /// string. Characters at the end that later characters could combine
  /// with are dropped. Do not rely on that for correctness: the final
  /// string must still start with the same base characters.
  public mutating func requirePrefix(_ prefix: String) {
    requirePrefix(exactly: CtyValue.safeKnownPrefix(of: prefix))
  }

  /// Says that a string starts with the prefix, and never drops characters
  /// from the end of the prefix.
  ///
  /// Use it only if no later character can combine with the end of the
  /// prefix into one grapheme cluster. If you cannot be sure of that, use
  /// ``requirePrefix(_:)``.
  public mutating func requirePrefix(exactly prefix: String) {
    guard var draft = refineable else { return }
    guard case .string(let current) = draft.kind else {
      preconditionFailure(
        "cannot refine string prefix for a \(original.type) value")
    }

    // The prefix must have the same normalization as a string value, so
    // that it compares with one.
    let prefix = CtyValue.normalizedString(prefix)

    // The prefix of a known string must match it, byte for byte.
    if original.isKnown && !original.isNull {
      precondition(
        Self.overlapMatches(original.stringValue, prefix),
        "refined prefix is inconsistent with known value")
    }
    // The overlap of the new prefix and an earlier one must match.
    precondition(
      Self.overlapMatches(current, prefix),
      "refined prefix is inconsistent with previous refined prefix")

    // Keep the new prefix only if it is longer.
    if prefix.utf8.count > current.utf8.count {
      draft.kind = .string(prefix: prefix)
    }
    self.draft = draft
  }

  /// Whether the two strings have the same bytes up to the length of the
  /// shorter one.
  private static func overlapMatches(_ a: String, _ b: String) -> Bool {
    let length = Swift.min(a.utf8.count, b.utf8.count)
    return a.utf8.prefix(length).elementsEqual(b.utf8.prefix(length))
  }

  /// The value with all of the refinements and with its marks.
  package var refinedValue: CtyValue {
    unmarkedNewValue.withMarks(marks)
  }

  private var unmarkedNewValue: CtyValue {
    if original.isKnown || original == .dynamic { return original }
    guard let draft else {
      preconditionFailure("cannot refine a \(original.type) value")
    }

    // Some refinements leave only one value, or let us give a more detailed
    // value.
    switch draft.isNull {
    case .true:
      // There is only one null value of each type.
      return .null(original.type)
    case .false:
      switch draft.kind {
      case .number(let bounds):
        // Equal inclusive bounds leave only that number.
        if bounds.minInclusive && bounds.maxInclusive, let min = bounds.min,
          let max = bounds.max
        {
          let eq = min.isEqual(to: max)
          if eq.isKnown && eq.boolValue { return min }
        }
      case .collection(let minLength, let maxLength) where minLength == maxLength:
        switch original.type.kind {
        // A collection of length zero is empty.
        case .list(let elementType) where minLength == 0: return .emptyList(of: elementType)
        case .set(let elementType) where minLength == 0: return .emptySet(of: elementType)
        case .map(let elementType) where minLength == 0: return .emptyMap(of: elementType)
        case .list(let elementType):
          // A list of known length is a known list of unknown elements.
          // They have the element type, so the list cannot throw.
          return try! .list(
            of: elementType, Array(repeating: .unknown(elementType), count: minLength))
        case .set(let elementType) where minLength == 1:
          // The one element of a set of length one cannot merge with
          // another, so the set is a known set of one unknown element.
          // It has the element type, so the set cannot throw.
          return try! .set(of: elementType, [.unknown(elementType)])
        default:
          break
        }
      default:
        break
      }
    case .unknown:
      break
    }

    return CtyValue(type: original.type, storage: .unknown(.init(refinement: draft)))
  }
}

/// The refinements of an unknown value: the facts that limit its content.
package struct Refinement: Sendable, Equatable {
  /// A bool that can also be unknown.
  package enum Tristate: Sendable, Equatable {
    case unknown
    case `true`
    case `false`
  }

  /// The refinements that depend on the type.
  package enum Kind: Sendable, Equatable {
    /// Only whether the value is null: for bools, objects, tuples,
    /// capsules and the null value of the dynamic type.
    case nullable
    /// The known prefix of a string.
    case string(prefix: String)
    /// The bounds of a number.
    indirect case number(NumberBounds)
    /// The bounds of the length of a collection.
    case collection(minLength: Int, maxLength: Int)
  }

  /// The bounds of a number.
  package struct NumberBounds: Sendable, Equatable {
    /// The lower bound, or `nil` if there is none.
    package var min: CtyValue?
    /// The upper bound, or `nil` if there is none.
    package var max: CtyValue?
    package var minInclusive = false
    package var maxInclusive = false

    /// Stops the program if the lower bound is greater than the upper
    /// bound.
    func assertConsistent() {
      // Only one bound has nothing to be inconsistent with.
      guard let min, let max else { return }
      let ok = minInclusive != maxInclusive ? min.isLess(than: max) : min.isLessThanOrEqual(to: max)
      precondition(
        !(ok.isKnown && !ok.boolValue),
        "number lower bound \(min) is greater than upper bound \(max)"
      )
    }
  }

  /// Whether the value is null.
  package var isNull: Tristate
  package var kind: Kind

  init(_ kind: Kind, isNull: Tristate = .unknown) {
    self.kind = kind
    self.isNull = isNull
  }
}
