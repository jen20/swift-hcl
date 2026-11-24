extension CtyValue {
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
}
