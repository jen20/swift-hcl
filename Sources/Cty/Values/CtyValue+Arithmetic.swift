extension CtyValue {
  /// The result of a number operation on one operand, lifted over marks
  /// and unknown values.
  ///
  /// The operand loses its marks, and the result gets them. If the operand
  /// is unknown or of the dynamic type, the result is an unknown
  /// number, refined as not null, that `unknown` gets to refine further;
  /// `known` does not run. Otherwise the result is what `known` gives.
  /// Both closures get the operand without its marks.
  ///
  /// - Precondition: The operand is a number, or of the dynamic
  ///   type.
  static func numberOperation(
    _ x: CtyValue,
    unknown: (_ x: CtyValue, _ result: CtyValue) -> CtyValue = { $1 },
    known: (_ x: CtyValue) throws -> CtyValue
  ) rethrows -> CtyValue {
    try liftedOperation([x], required: .number, returning: .number) {
      unknown($0[0], $1)
    } known: {
      try known($0[0])
    }
  }

  /// The result of a number operation on two operands, lifted over marks
  /// and unknown values.
  ///
  /// The operands lose their marks, and the result gets the marks of both.
  /// If an operand is unknown or of the dynamic type, the result is
  /// an unknown number, refined as not null, that `unknown` gets to refine
  /// further; `known` does not run. Otherwise the result is what `known`
  /// gives. Both closures get the operands without their marks.
  ///
  /// - Precondition: Both operands are numbers, or of the dynamic
  ///   type.
  static func numberOperation(
    _ x: CtyValue, _ y: CtyValue,
    unknown: (_ x: CtyValue, _ y: CtyValue, _ result: CtyValue) -> CtyValue = { $2 },
    known: (_ x: CtyValue, _ y: CtyValue) throws -> CtyValue
  ) rethrows -> CtyValue {
    try liftedOperation([x, y], required: .number, returning: .number) {
      unknown($0[0], $0[1], $1)
    } known: {
      try known($0[0], $0[1])
    }
  }

  /// The result of an operation on operands of one primitive type, lifted
  /// over marks and unknown values.
  ///
  /// The operands lose their marks, and the result gets the marks of all
  /// of them. If an operand is unknown or of the dynamic type, the
  /// result is an unknown value of type `returning`, refined as not null,
  /// that `unknown` can refine further or replace with a known value;
  /// `known` does not run. Otherwise the result is what `known` gives.
  /// Both closures get the operands without their marks.
  ///
  /// - Precondition: Each operand is of type `required`, or of the
  ///   dynamic type.
  static func liftedOperation(
    _ operands: [CtyValue],
    required: CtyType,
    returning: CtyType,
    unknown: (_ operands: [CtyValue], _ result: CtyValue) -> CtyValue = { $1 },
    known: (_ operands: [CtyValue]) throws -> CtyValue
  ) rethrows -> CtyValue {
    let unmarked = operands.map { $0.unmarked() }
    let values = unmarked.map(\.value)
    let result: CtyValue
    if let shortCircuit = typeCheckOrStop(required: required, returning: returning, values) {
      result = unknown(values, forceShortCircuitType(shortCircuit, returning)!.refinedAsNotNull())
    } else {
      result = try known(values)
    }
    return result.withMarks(unmarked.map(\.marks))
  }

  /// The sum of two numbers.
  ///
  /// The result is an unknown number, refined as not null, if an operand
  /// is unknown. The ranges of the operands then bound its range. The
  /// result has the marks of both operands.
  ///
  /// - Throws: ``CtyError`` if the numbers are infinities with opposite
  ///   signs, whose sum is not a number.
  /// - Precondition: Both values are numbers, or of the dynamic
  ///   type.
  public func adding(_ other: CtyValue) throws -> CtyValue {
    try CtyValue.numberOperation(self, other) { x, y, result in
      result.refined(byRangeOf: .add, x.range, y.range)
    } known: { x, y in
      let (a, b) = (x.numberStorage, y.numberStorage)
      if a.isInfinite && b.isInfinite && a.sign != b.sign {
        throw CtyError("can't compute sum of opposing infinities")
      }
      return CtyValue(number: a.adding(b))
    }
  }

  /// The difference of two numbers.
  ///
  /// The result is an unknown number, refined as not null, if an operand
  /// is unknown. The ranges of the operands then bound its range. The
  /// result has the marks of both operands.
  ///
  /// - Throws: ``CtyError`` if the numbers are infinities with equal
  ///   signs, whose difference is not a number.
  /// - Precondition: Both values are numbers, or of the dynamic
  ///   type.
  public func subtracting(_ other: CtyValue) throws -> CtyValue {
    try CtyValue.numberOperation(self, other) { x, y, result in
      result.refined(byRangeOf: .subtract, x.range, y.range)
    } known: { x, y in
      let (a, b) = (x.numberStorage, y.numberStorage)
      if a.isInfinite && b.isInfinite && a.sign == b.sign {
        throw CtyError("can't subtract infinity from itself")
      }
      return try x.adding(y.negated())
    }
  }

  /// The number with its sign flipped.
  ///
  /// The result is an unknown number, refined as not null, if the value is
  /// unknown. The result has the marks of the value.
  ///
  /// - Precondition: The value is a number, or of the dynamic
  ///   type.
  public func negated() -> CtyValue {
    CtyValue.numberOperation(self) { x in
      CtyValue(number: x.numberStorage.negated)
    }
  }

  /// The product of two numbers.
  ///
  /// The result has the larger precision of the operands, or more if the
  /// exact product needs it, up to 512 bits. If an operand is unknown, the
  /// result is an unknown number, refined as not null, whose range the
  /// ranges of the operands bound. It is zero if the other operand is
  /// ``zero`` itself or a copy of it. Another zero, such as
  /// `.number(0.0)`, gives an unknown
  /// result. The result has the marks of both operands.
  ///
  /// - Throws: ``CtyError`` if one number is zero and the other an
  ///   infinity, whose product is not a number.
  /// - Precondition: Both values are numbers, or of the dynamic
  ///   type.
  public func multiplied(by other: CtyValue) throws -> CtyValue {
    try CtyValue.numberOperation(self, other) { x, y, result in
      // A value that is `.zero` itself makes the result zero.
      if x.isIdentical(to: .zero) || y.isIdentical(to: .zero) { return .zero }
      return result.refined(byRangeOf: .multiply, x.range, y.range)
    } known: { x, y in
      let (x, y) = (x.numberStorage, y.numberStorage)
      if x.sign == 0 && y.isInfinite || x.isInfinite && y.sign == 0 {
        throw CtyError("can't multiply zero by infinity")
      }
      // First the product with a high precision. Then back to the larger
      // precision of the operands, or to the one that the product needs.
      let product = x.multiplied(by: y, precision: 512)
      let precision = Swift.max(x.precision, y.precision, product.minimumPrecision)
      return CtyValue(number: product.rounded(toPrecision: precision))
    }
  }

  /// The quotient of two numbers.
  ///
  /// If the other number is zero, the result is an infinity with the sign
  /// of this number. Check for zero first if you do not want infinities.
  /// If an operand is unknown, the result is an unknown number, refined as
  /// not null. The result has the marks of both operands.
  ///
  /// - Throws: ``CtyError`` if the numbers are both zero or both
  ///   infinities, whose quotient is not a number.
  /// - Precondition: Both values are numbers, or of the dynamic
  ///   type.
  public func divided(by other: CtyValue) throws -> CtyValue {
    // Division is not monotone if the divisor can be zero, so the range of
    // an unknown result is not refined.
    try CtyValue.numberOperation(self, other) { x, y in
      let (x, y) = (x.numberStorage, y.numberStorage)
      if x.sign == 0 && y.sign == 0 || x.isInfinite && y.isInfinite {
        throw CtyError("can't divide zero by zero or infinity by infinity")
      }
      return CtyValue(number: x.divided(by: y))
    }
  }

  /// The remainder of the division of two numbers, truncated to an
  /// integer: `x - y * trunc(x / y)`. The result has the sign of this
  /// number.
  ///
  /// If an operand is ``positiveInfinity`` or ``negativeInfinity`` itself,
  /// or a copy of one, the result is the infinity of ``multiplied(by:)``.
  /// Else, if the other number is zero, the result is this number. If an
  /// operand is unknown, the result is an unknown number, refined as not
  /// null. The result has the marks of both operands.
  ///
  /// The operation suits natural numbers that are not zero best. Callers
  /// can reject other numbers, or define their own operation.
  ///
  /// - Throws: ``CtyError`` if the remainder is not a number: for zero
  ///   and ``positiveInfinity`` or ``negativeInfinity``, for any infinity
  ///   as the divisor of another number, and for an infinity divided by a
  ///   number that is not zero.
  /// - Precondition: Both values are numbers, or of the dynamic
  ///   type.
  public func truncatingRemainder(dividingBy other: CtyValue) throws -> CtyValue {
    try CtyValue.numberOperation(self, other) { value, other in
      let (x, y) = (value.numberStorage, other.numberStorage)
      let zeroAndInfinity = CtyError("can't use modulo with zero and infinity")
      // Multiply gives an infinity of the right sign.
      if value.isIdenticalToAnInfinity || other.isIdenticalToAnInfinity {
        if x.sign == 0 && y.isInfinite || x.isInfinite && y.sign == 0 { throw zeroAndInfinity }
        return try value.multiplied(by: other)
      }
      if other == .zero { return value }
      // y * trunc(x / y) is zero times an infinity, or trunc(x / y) is not
      // a number.
      if y.isInfinite { throw zeroAndInfinity }
      // trunc(x / y) is an infinity, which has no integer.
      if x.isInfinite {
        throw CtyError("can't use modulo with an infinite dividend and a finite divisor")
      }

      // Each step rounds to the precision of x.
      guard let truncated = x.divided(by: y).integer else {
        throw CtyError("the quotient of the numbers is too large for modulo")
      }
      let quotient = BigNumber.Float(truncated, precision: x.precision)
      let product = y.multiplied(by: quotient, precision: x.precision)
      return CtyValue(number: x.subtracting(product, precision: x.precision))
    }
  }

  /// The absolute value of a number.
  ///
  /// If the value is unknown, the result is an unknown number, refined as
  /// not null and not negative. The result has the marks of the value.
  ///
  /// - Precondition: The value is a number, or of the dynamic
  ///   type.
  public var magnitude: CtyValue {
    CtyValue.numberOperation(self) { _, result in
      result.refined { $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.unknown(.number))) }
    } known: { x in
      CtyValue(number: x.numberStorage.magnitude)
    }
  }
}
