/// A conversion between two primitive types.
enum PrimitiveConversion {
  case numberToString
  case boolToString
  case stringToNumber
  case stringToBool

  func convert(_ value: CtyValue, at path: PathLink?) throws -> CtyValue {
    switch self {
    case .numberToString:
      return .string(value.decimalString)
    case .boolToString:
      return .string(value.boolValue ? "true" : "false")
    case .stringToNumber:
      do {
        return try CtyValue.number(parsing: value.stringValue)
      } catch {
        throw CtyConvert.pathError(at: path, "a number is required")
      }
    case .stringToBool:
      switch value.stringValue {
      case "true", "1":
        return .true
      case "false", "0":
        return .false
      default:
        switch value.stringValue.lowercased() {
        case "true":
          throw CtyConvert.pathError(
            at: path, #"a bool is required; to convert from string, use lowercase "true""#)
        case "false":
          throw CtyConvert.pathError(
            at: path, #"a bool is required; to convert from string, use lowercase "false""#)
        default:
          throw CtyConvert.pathError(at: path, "a bool is required")
        }
      }
    }
  }
}

extension CtyConvert {
  /// The conversion between two primitive types, or `nil` if there is none.
  /// Conversions to string are safe. Conversions from string are unsafe.
  static func primitiveConversion(_ source: CtyType, _ target: CtyType, unsafe: Bool)
    -> PrimitiveConversion?
  {
    switch (source, target) {
    case (.number, .string): .numberToString
    case (.bool, .string): .boolToString
    case (.string, .number) where unsafe: .stringToNumber
    case (.string, .bool) where unsafe: .stringToBool
    default: nil
    }
  }
}
