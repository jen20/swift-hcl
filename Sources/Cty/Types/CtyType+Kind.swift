extension CtyType {
  /// The form of a type, with the types that it is made of.
  public enum Kind: Hashable, Sendable {
    /// The Boolean type.
    case bool
    /// The number type.
    case number
    /// The string type.
    case string
    /// The dynamic type, which stands for a type that is not known.
    case dynamic
  }

  /// The form of the type, with the types that it is made of.
  public var kind: Kind {
    switch storage {
    case .primitive(.bool): .bool
    case .primitive(.number): .number
    case .primitive(.string): .string
    case .dynamic: .dynamic
    }
  }

  /// Whether the type is the Boolean, number or string type.
  var isPrimitive: Bool {
    if case .primitive = storage { true } else { false }
  }
}
