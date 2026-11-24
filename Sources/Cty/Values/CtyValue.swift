/// A cty value: one datum, which always has a type and can be known,
/// unknown or null.
///
/// Values are immutable. Operations on values stay within the type system
/// and return values. Accessors such as ``stringValue`` require a known,
/// non-null, unmarked value of the expected type. When reading a value
/// supplied by a caller or configuration file, use a throwing accessor
/// such as ``asString()``.
///
/// `==` is raw equality: the values are exactly the same, including null
/// and unknown values. It does not follow the cty rules for equality.
public struct CtyValue: Sendable {
  /// The content of a value.
  package enum Storage: Sendable {
    case null
    case unknown
    case bool(Bool)
    /// A number. The identity marks the storage of ``CtyValue/zero``,
    /// ``CtyValue/positiveInfinity`` and ``CtyValue/negativeInfinity``,
    /// which some operations treat apart from other equal numbers. Copies
    /// of those values keep it, and no operation makes it.
    case number(BigNumber.Float, identity: NumberIdentity? = nil)
    case string(String)
  }

  /// The number values that some operations compare by identity, not by value.
  package enum NumberIdentity: Sendable {
    case zero
    case positiveInfinity
    case negativeInfinity
  }

  /// The type of the value.
  public let type: CtyType

  package let storage: Storage

  init(type: CtyType, storage: Storage) {
    self.type = type
    self.storage = storage
  }

  /// Whether the value is known (that is, not an unknown value).
  ///
  /// Unknown values only originate from code that constructs one explicitly
  /// or from operations on another unknown value. If an application never
  /// introduces unknown values, it will never encounter them.
  public var isKnown: Bool {
    switch storage {
    case .unknown: false
    default: true
    }
  }

  /// Whether the value is null.
  ///
  /// A value of any type can be null, but operating on a null value triggers
  /// a precondition failure. No operation produces a null value on its own,
  /// so an application that never creates one will never encounter one.
  public var isNull: Bool {
    switch storage {
    case .null: true
    default: false
    }
  }
}
