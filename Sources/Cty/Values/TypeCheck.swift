extension CtyValue {
  /// Checks that the values have the required type, and gives the result
  /// of an operation that must not run: an unknown value of the dynamic
  /// type if a value has it, or an unknown value of the return
  /// type if a value is unknown. Otherwise `nil`.
  static func typeCheck(
    required: CtyType, returning result: CtyType, _ values: [CtyValue]
  ) throws(CtyError) -> CtyValue? {
    var hasDynamic = false
    var hasUnknown = false
    for (i, value) in values.enumerated() {
      if value.type == .dynamic {
        hasDynamic = true
        continue
      }
      if value.type != required {
        throw CtyError(
          "\(required.friendlyName) is required, but operand \(i + 1) is \(value.type.friendlyName)"
        )
      }
      if !value.isKnown {
        hasUnknown = true
      }
    }
    if hasDynamic {
      return CtyValue(type: .dynamic, storage: .unknown(.totally))
    }
    if hasUnknown {
      return CtyValue(type: result, storage: .unknown(.totally))
    }
    return nil
  }

  /// ``typeCheck(required:returning:_:)``, triggering a precondition failure on
  /// a type mismatch.
  static func typeCheckOrStop(
    required: CtyType, returning result: CtyType, _ values: [CtyValue]
  ) -> CtyValue? {
    do {
      return try typeCheck(required: required, returning: result, values)
    } catch {
      preconditionFailure(error.message)
    }
  }

  /// The result of ``typeCheckOrStop(required:returning:_:)``, with an
  /// unknown value of the dynamic type replaced by an unknown value
  /// of the given type. Use it for an operation that always gives a value
  /// of that type.
  static func forceShortCircuitType(_ shortCircuit: CtyValue?, _ type: CtyType) -> CtyValue? {
    guard let shortCircuit else { return nil }
    if shortCircuit.type == .dynamic {
      return CtyValue(type: type, storage: .unknown(.totally))
    }
    precondition(
      shortCircuit.type == type,
      "the operation gave a \(shortCircuit.type) value, not a \(type) value")
    return shortCircuit
  }
}
