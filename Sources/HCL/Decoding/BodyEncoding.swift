import Cty

extension HCLTyped {
  /// Checks each part of a value before the writer reads it as a literal.
  package static func validateLiteral(_ value: CtyValue) throws(CtyPathError) {
    try value.walk { path, part throws(CtyPathError) in
      if part.isMarked {
        throw CtyPathError(path: path, message: "cannot write a marked value as an HCL literal")
      }
      if !part.isKnown {
        throw CtyPathError(path: path, message: "cannot write an unknown value as an HCL literal")
      }
      if part.isNull { return .skipChildren }
      if part.type.isCapsuleType {
        throw CtyPathError(path: path, message: "cannot write a capsule as an HCL literal")
      }
      if part.type == .number && part.bigFloatValue.isInfinite {
        throw CtyPathError(path: path, message: "cannot write infinity as an HCL literal")
      }
      return .visitChildren
    }
  }
}
