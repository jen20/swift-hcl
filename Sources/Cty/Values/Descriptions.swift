// The texts that types and values print as.

extension CtyType: CustomStringConvertible, CustomDebugStringConvertible {
  /// The type in the form of an HCL type expression, such as `string`.
  public var description: String {
    switch kind {
    case .string: "string"
    case .bool: "bool"
    case .number: "number"
    case .dynamic: "any"
    }
  }

  /// The ``description``, with the name of the Swift type.
  public var debugDescription: String { "CtyType(\(description))" }
}

extension CtyValue: CustomStringConvertible, CustomDebugStringConvertible {
  /// The value as short text that reads like HCL, such as `"web"` or `80`.
  ///
  /// The text is for messages and logs, and it can change in a later
  /// version. A null value prints as `null(string)`, and an unknown value as
  /// `unknown(string)`.
  public var description: String {
    switch storage {
    case .null: "null(\(type))"
    case .unknown: "unknown(\(type))"
    case .bool(let bool): bool ? "true" : "false"
    case .number: decimalString
    case .string(let string): quoteString(string)
    }
  }

  /// The ``description`` with the type of the value.
  public var debugDescription: String { "CtyValue(\(type): \(description))" }
}
