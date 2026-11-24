extension CtyConvert {
  static func conversionToCapsule(
    _ source: CtyType, _ target: CtyType,
    _ make: (CtyType) -> (@Sendable (CtyValue, CtyPath) throws -> any Sendable)?
  ) -> Plan? {
    guard let convert = make(source) else { return nil }
    return (.toCapsule(target, convert), [])
  }

  static func conversionFromCapsule(
    _ source: CtyType, _ target: CtyType,
    _ make: (CtyType) -> (@Sendable (any Sendable, CtyPath) throws -> CtyValue)?
  ) -> Plan? {
    guard let convert = make(target) else { return nil }
    return (.fromCapsule(convert), [])
  }
}
