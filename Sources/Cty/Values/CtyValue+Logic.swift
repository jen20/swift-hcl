extension CtyValue {
  /// The logical inverse of a bool.
  ///
  /// The result is an unknown bool, refined as not null, if the value is
  /// unknown. The result has the marks of the value.
  ///
  /// - Precondition: The value is a bool, or of the dynamic type.
  public func not() -> CtyValue {
    CtyValue.liftedOperation([self], required: .bool, returning: .bool) { values in
      .bool(!values[0].boolValue)
    }
  }

  /// The logical and of two bools.
  ///
  /// If an operand is unknown, the result is ``false`` if the other is
  /// ``false``, and else an unknown bool, refined as not null. The result
  /// has the marks of both operands.
  ///
  /// - Precondition: Both values are bools, or of the dynamic type.
  public func and(_ other: CtyValue) -> CtyValue {
    CtyValue.liftedOperation([self, other], required: .bool, returning: .bool) { values, result in
      values.contains(.false) ? .false : result
    } known: { values in
      .bool(values[0].boolValue && values[1].boolValue)
    }
  }

  /// The logical or of two bools.
  ///
  /// If an operand is unknown, the result is ``true`` if the other is
  /// ``true``, and else an unknown bool, refined as not null. The result
  /// has the marks of both operands.
  ///
  /// - Precondition: Both values are bools, or of the dynamic type.
  public func or(_ other: CtyValue) -> CtyValue {
    CtyValue.liftedOperation([self, other], required: .bool, returning: .bool) { values, result in
      values.contains(.true) ? .true : result
    } known: { values in
      .bool(values[0].boolValue || values[1].boolValue)
    }
  }

  /// Whether this number is less than the other, as a bool value.
  ///
  /// If an operand is unknown, the ranges of the operands can still give
  /// a known result. Otherwise the result is an unknown bool, refined as
  /// not null. The result has the marks of both operands.
  ///
  /// - Precondition: Both values are numbers, or of the dynamic
  ///   type.
  public func isLess(than other: CtyValue) -> CtyValue {
    compare(other, less: true)
  }

  /// Whether this number is greater than the other, as a bool value.
  ///
  /// If an operand is unknown, the ranges of the operands can still give
  /// a known result. Otherwise the result is an unknown bool, refined as
  /// not null. The result has the marks of both operands.
  ///
  /// - Precondition: Both values are numbers, or of the dynamic
  ///   type.
  public func isGreater(than other: CtyValue) -> CtyValue {
    compare(other, less: false)
  }

  /// ``isLess(than:)`` or ``isEqual(to:)``, combined with ``or(_:)``.
  public func isLessThanOrEqual(to other: CtyValue) -> CtyValue {
    isLess(than: other).or(isEqual(to: other))
  }

  /// ``isGreater(than:)`` or ``isEqual(to:)``, combined with ``or(_:)``.
  public func isGreaterThanOrEqual(to other: CtyValue) -> CtyValue {
    isGreater(than: other).or(isEqual(to: other))
  }

  /// `lessThan` if `less`, else `greaterThan`.
  private func compare(_ other: CtyValue, less: Bool) -> CtyValue {
    CtyValue.liftedOperation([self, other], required: .number, returning: .bool) {
      values, result in
      // The ranges can give a known answer for unknown values. All
      // bounds count as exclusive here.
      let valueRange = values[0].range
      let otherRange = values[1].range
      guard valueRange.type == .number && otherRange.type == .number else {
        return result
      }
      // For LessThan: true if this max < other min; false if this
      // min > other max. GreaterThan swaps the roles.
      let (valueMin, valueMax) = valueRange.limits
      let (otherMin, otherMax) = otherRange.limits
      let (trueA, trueB, falseA, falseB) =
        less
        ? (valueMax, otherMin, valueMin, otherMax)
        : (otherMax, valueMin, otherMin, valueMax)
      if trueA.isKnown && trueB.isKnown && trueA.isLess(than: trueB).boolValue {
        return .true
      }
      if falseA.isKnown && falseB.isKnown && falseA.isGreater(than: falseB).boolValue {
        return .false
      }
      return result
    } known: { values in
      let (value, other) = (values[0].numberStorage, values[1].numberStorage)
      return .bool(less ? value < other : value > other)
    }
  }
}
