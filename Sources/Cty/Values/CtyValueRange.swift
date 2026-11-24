extension CtyValue {
  /// What is known about the range of the value.
  ///
  /// For an unknown value, the range gives its refinements: the facts that
  /// limit its final content beyond its type. A known value gives a range
  /// that describes it as closely as a range can, so that code can handle
  /// known and unknown values in the same way.
  ///
  /// - Precondition: The value is not marked.
  public var range: CtyValueRange {
    precondition(!isMarked, "a marked value has no range; remove the marks first")

    // An unknown value has its own refinements.
    if case .unknown(let unknown) = storage {
      // An unrefined value gets an unconstrained refinement, so that the
      // range always has one.
      return CtyValueRange(type: type, raw: unknown.refinement ?? Refinement(.nullable))
    }

    // A null value is only null.
    if isNull {
      return CtyValueRange(type: type, raw: Refinement(.nullable, isNull: .true))
    }

    // A known value gets refinements that match it exactly. It is not
    // null.
    let kind: Refinement.Kind
    if type == .string {
      kind = .string(prefix: stringValue)
    } else if type == .number {
      kind = .number(
        Refinement.NumberBounds(min: self, max: self, minInclusive: true, maxInclusive: true))
    } else if type.isCollectionType {
      let length = self.length
      if length.isKnown, let count = length.intValue {
        kind = .collection(minLength: count, maxLength: count)
      } else {
        kind = .collection(minLength: 0, maxLength: Int.max)
      }
    } else {
      // Otherwise, the value is at least not null.
      kind = .nullable
    }
    return CtyValueRange(type: type, raw: Refinement(kind, isNull: .false))
  }

  /// Whether the value can be null: it is null, or it is unknown and not
  /// refined as not null.
  var canBeNull: Bool {
    if isKnown { return isNull }
    return range.canBeNull
  }

  /// Whether the value is a bool that is known and true.
  var isKnownTrue: Bool { isKnown && boolValue }
}

extension CtyValue {
  /// A monotone arithmetic operation for ``refined(byRangeOf:_:_:)``.
  enum RangeOperation {
    case add
    case subtract
    case multiply

    /// The operation on two numbers, or an unknown number for the cases on
    /// infinities that have no result.
    func apply(_ a: CtyValue, _ b: CtyValue) -> CtyValue {
      do {
        switch self {
        case .add: return try a.adding(b)
        case .subtract: return try a.subtracting(b)
        case .multiply: return try a.multiplied(by: b)
        }
      } catch {
        return .unknown(.number)
      }
    }
  }

  /// The value with bounds for the result of a monotone operation on
  /// numbers in the two ranges.
  ///
  /// The bounds are a superset of the range of the result: they ignore
  /// whether the bounds of the operands are inclusive, and are always
  /// inclusive.
  func refined(
    byRangeOf operation: RangeOperation, _ a: CtyValueRange, _ b: CtyValueRange
  ) -> CtyValue {
    let (aMin, aMax) = a.limits
    let (bMin, bMax) = b.limits

    let v1 = operation.apply(aMin, bMin)
    let v2 = operation.apply(aMin, bMax)
    let v3 = operation.apply(aMax, bMin)
    let v4 = operation.apply(aMax, bMax)

    let newMin = CtyValue.mostNumberValue({ $0.isLess(than: $1) }, v1, v2, v3, v4)
    let newMax = CtyValue.mostNumberValue({ $0.isGreater(than: $1) }, v1, v2, v3, v4)

    // An unknown bound adds nothing.
    return refined {
      if !newMin.isEqual(to: .negativeInfinity).isKnownTrue {
        $0.limitNumber(from: .inclusive(newMin))
      }
      if !newMax.isEqual(to: .positiveInfinity).isKnownTrue {
        $0.limitNumber(to: .inclusive(newMax))
      }
    }
  }

  /// The value that wins `more` against each of the others, or an unknown
  /// number if a comparison is unknown.
  static func mostNumberValue(
    _ more: (CtyValue, CtyValue) -> CtyValue, _ first: CtyValue, _ rest: CtyValue...
  ) -> CtyValue {
    var result = first
    for value in rest {
      let isMore = more(value, result)
      if !isMore.isKnown { return .unknown(.number) }
      if isMore.boolValue { result = value }
    }
    return result
  }
}

/// What is known about the range of a value. ``CtyValue/range`` gives one.
///
/// It matters most for unknown values: it gives the refinements of the
/// value, which limit its content beyond its type.
public struct CtyValueRange: Sendable {
  /// The type of the value, as precisely as it is known.
  public let type: CtyType
  let raw: Refinement

  /// An end of the range of a number.
  public enum Bound: Equatable, Sendable {
    /// There is no limit at this end.
    case unbounded

    /// The limit is the number, which is in the range.
    case inclusive(CtyValue)

    /// The limit is the number, which is not in the range.
    case exclusive(CtyValue)

    /// The number at the limit, or `nil` if there is no limit.
    public var value: CtyValue? {
      switch self {
      case .unbounded: nil
      case .inclusive(let value), .exclusive(let value): value
      }
    }

    init(_ value: CtyValue?, inclusive: Bool) {
      self =
        switch value {
        case nil: .unbounded
        case .some(let value): inclusive ? .inclusive(value) : .exclusive(value)
        }
    }
  }

  /// Whether the value can be null. It is `false` only if the value is sure
  /// not to be null.
  public var canBeNull: Bool { raw.isNull != .false }

  /// The lower bound of a number.
  ///
  /// If the value can be null, the bound applies only if it is not. A value
  /// of type ``CtyType/dynamic`` has no bound.
  ///
  /// - Precondition: The type is number or ``CtyType/dynamic``.
  public var lowerBound: Bound {
    requireType(type == .number, "number")
    guard case .number(let bounds) = raw.kind else { return .unbounded }
    return Bound(bounds.min, inclusive: bounds.minInclusive)
  }

  /// The upper bound of a number.
  ///
  /// If the value can be null, the bound applies only if it is not. A value
  /// of type ``CtyType/dynamic`` has no bound.
  ///
  /// - Precondition: The type is number or ``CtyType/dynamic``.
  public var upperBound: Bound {
    requireType(type == .number, "number")
    guard case .number(let bounds) = raw.kind else { return .unbounded }
    return Bound(bounds.max, inclusive: bounds.maxInclusive)
  }

  /// A prefix that the string is sure to have, or `nil` if none is known.
  ///
  /// If the value can be null, the prefix applies only if it is not. The
  /// prefix is normalized as string values are, so it is also a prefix of
  /// the bytes of the string.
  ///
  /// - Precondition: The type is string or ``CtyType/dynamic``.
  public var stringPrefix: String? {
    requireType(type == .string, "string")
    guard case .string(let prefix) = raw.kind, !prefix.isEmpty else { return nil }
    return prefix
  }

  /// The smallest length that a collection can have.
  ///
  /// If the value can be null, the length applies only if it is not.
  ///
  /// - Precondition: The type is a collection type or ``CtyType/dynamic``.
  public var minimumLength: Int {
    requireType(type.isCollectionType, "collection")
    if case .collection(let minLength, _) = raw.kind { return minLength }
    return 0
  }

  /// The largest length that a collection can have, or `nil` if there is no
  /// limit.
  ///
  /// If the value can be null, the length applies only if it is not.
  ///
  /// - Precondition: The type is a collection type or ``CtyType/dynamic``.
  public var maximumLength: Int? {
    requireType(type.isCollectionType, "collection")
    if case .collection(_, let maxLength) = raw.kind, maxLength != Int.max { return maxLength }
    return nil
  }

  /// Stops the program if the range is of another kind of value. The range of
  /// a value of unknown type has no limits of any kind.
  private func requireType(_ isRightType: Bool, _ kind: String) {
    precondition(
      isRightType || type == .dynamic, "the range of a \(type.friendlyName) has no \(kind) bounds")
  }

  /// The smallest and the largest number in the range, with the infinities
  /// for a missing bound.
  var limits: (lower: CtyValue, upper: CtyValue) {
    (lowerBound.value ?? .negativeInfinity, upperBound.value ?? .positiveInfinity)
  }

  /// Whether the range includes the value, as a bool value.
  ///
  /// The result is ``CtyValue/true`` if the range is sure to include the
  /// value, ``CtyValue/false`` if it is sure not to, and an unknown bool
  /// if there is not enough information. The rules are not complete: they
  /// can give an unknown result where a known one is possible, and later
  /// versions can give known results in more cases. They mostly try to
  /// prove that the value is not in the range.
  public func includes(_ value: CtyValue) -> CtyValue {
    let unknownResult = CtyValue.unknown(.bool).refinedAsNotNull()

    switch raw.isNull {
    case .true:
      return value.isNull ? .true : .false
    case .false:
      // A value that is not null can still be in the range, which the
      // checks below decide.
      if value.isNull { return .false }
    case .unknown:
      break
    }
    // A range with both null and non-null values includes null.
    if value.isNull { return .true }
    // A value that does not conform to the type is not in the range.
    if !value.type.conformanceErrors(to: type).isEmpty { return .false }
    // Nothing more can be checked for a value of unknown type.
    if value.type == .dynamic { return unknownResult }

    switch raw.kind {
    case .string:
      if value.isKnown {
        let prefix = stringPrefix ?? ""
        if !value.stringValue.utf8.starts(with: prefix.utf8) { return .false }
      }
    case .collection:
      let length = value.length
      if length.isLess(than: .number(minimumLength)).isKnownTrue { return .false }
      if let maximumLength, length.isGreater(than: .number(maximumLength)).isKnownTrue {
        return .false
      }
    case .number:
      let isBelow =
        switch lowerBound {
        case .unbounded: false
        case .inclusive(let bound): value.isLess(than: bound).isKnownTrue
        case .exclusive(let bound): value.isLessThanOrEqual(to: bound).isKnownTrue
        }
      let isAbove =
        switch upperBound {
        case .unbounded: false
        case .inclusive(let bound): value.isGreater(than: bound).isKnownTrue
        case .exclusive(let bound): value.isGreaterThanOrEqual(to: bound).isKnownTrue
        }
      if isBelow || isAbove { return .false }
    case .nullable:
      break
    }

    // There is not enough information to decide.
    return unknownResult
  }
}
