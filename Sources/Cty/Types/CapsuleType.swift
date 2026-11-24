/// A capsule type: a cty type whose values carry Swift values of one type
/// through the cty type system.
///
/// ```swift
/// let connections = CtyCapsule<Connection>("connection")
/// let value = connections(connection)
/// let same = connections.wrappedValue(of: value) // Connection?
/// ```
///
/// Each capsule is a different cty type, even with the same name and wrapped
/// type, so keep it in a static constant. No cty operation makes a capsule
/// type, so an application that never makes one never gets one.
///
/// A capsule value supports no operation but equality. Two values are equal
/// if they wrap the same object, unless ``Operations`` says otherwise. Wrap
/// an instance of a class to compare by identity. A value without an
/// identity, such as a struct, is equal only to the capsule value that
/// wrapped it, and to its copies.
public struct CtyCapsule<Wrapped: Sendable>: Sendable {
  /// The cty type of the values.
  public let type: CtyType

  /// A new capsule type.
  ///
  /// - Parameters:
  ///   - name: The friendly name of the type, usually a short lowercase name
  ///     for the users of the application.
  ///   - operations: The operations that the type implements itself.
  /// - Precondition: `operations` has ``Operations/areEqual`` if it has
  ///   ``Operations/equality``.
  public init(_ name: String, operations: Operations = Operations()) {
    type = .capsule(name, Wrapped.self, operations: CtyCapsuleOperations(operations))
  }

  /// A capsule value that wraps the Swift value.
  public func callAsFunction(_ wrapped: Wrapped) -> CtyValue {
    .capsule(type, wrapped)
  }

  /// The Swift value that the capsule value wraps, or `nil` if the value is
  /// of another type, or is null, unknown or marked.
  ///
  /// cty treats values as immutable, so treat the wrapped value as immutable
  /// too.
  public func wrappedValue(of value: CtyValue) -> Wrapped? {
    guard value.type == type, case .capsule(let box) = value.storage else { return nil }
    return box.value as? Wrapped
  }

  /// The operations that a capsule type implements itself.
  ///
  /// Each operation is optional. A capsule type does not support an
  /// operation that it does not implement.
  public struct Operations: Sendable {
    /// Whether two wrapped values are the same, for `==` and for the
    /// members of a set.
    ///
    /// If it is not set, two values are the same if they wrap the same
    /// object.
    public var areEqual: (@Sendable (Wrapped, Wrapped) -> Bool)?

    /// The result of ``CtyValue/isEqual(to:)`` for two wrapped values, which
    /// must be a value of type bool.
    ///
    /// It gets only values that are known and not null. If it is not set, the
    /// result comes from ``areEqual``. That suits only types that hold no cty
    /// values of their own, because a cty value in them can be unknown. If it
    /// is set, ``areEqual`` must be set too.
    public var equality: (@Sendable (Wrapped, Wrapped) -> CtyValue)?

    /// A key from which a set computes the hash of a wrapped value.
    ///
    /// It must give equal keys for values that ``areEqual`` finds equal. If it
    /// is not set, all values of the type go in one hash bucket of a set,
    /// which is correct but slow for large sets.
    public var hashKey: (@Sendable (Wrapped) -> String)?

    /// The conversion from a value of this capsule type to the given type,
    /// for ``CtyConversion``, or `nil` if there is none. The conversion gets
    /// the wrapped value and the path of the value, for its errors.
    public var conversionFrom:
      (@Sendable (CtyType) -> (@Sendable (Wrapped, CtyPath) throws -> CtyValue)?)?

    /// The conversion to this capsule type from a value of the given type,
    /// for ``CtyConversion``, or `nil` if there is none. The conversion gets
    /// the value and its path, and gives the value to wrap.
    public var conversionTo:
      (@Sendable (CtyType) -> (@Sendable (CtyValue, CtyPath) throws -> Wrapped)?)?

    /// The description of a capsule value that wraps the value. If it is
    /// not set, the value prints as the name of the type and the
    /// description of the wrapped value.
    public var describe: (@Sendable (Wrapped) -> String)?

    /// The data of an extension of the application for the given key, or
    /// `nil` if it does not know the key.
    ///
    /// The key should be of a type that the application owns.
    public var extensionData: (@Sendable (any Hashable & Sendable) -> (any Sendable)?)?

    /// The operations, each optional.
    public init(
      areEqual: (@Sendable (Wrapped, Wrapped) -> Bool)? = nil,
      equality: (@Sendable (Wrapped, Wrapped) -> CtyValue)? = nil,
      hashKey: (@Sendable (Wrapped) -> String)? = nil,
      conversionFrom: (
        @Sendable (CtyType) -> (@Sendable (Wrapped, CtyPath) throws -> CtyValue)?
      )? = nil,
      conversionTo: (
        @Sendable (CtyType) -> (@Sendable (CtyValue, CtyPath) throws -> Wrapped)?
      )? = nil,
      describe: (@Sendable (Wrapped) -> String)? = nil,
      extensionData: (@Sendable (any Hashable & Sendable) -> (any Sendable)?)? = nil
    ) {
      self.areEqual = areEqual
      self.equality = equality
      self.hashKey = hashKey
      self.conversionFrom = conversionFrom
      self.conversionTo = conversionTo
      self.describe = describe
      self.extensionData = extensionData
    }
  }
}

extension CtyCapsuleOperations {
  /// The operations of a typed capsule, on values of any type. The node of
  /// the capsule type makes sure that each value is of the wrapped type.
  init<Wrapped: Sendable>(_ typed: CtyCapsule<Wrapped>.Operations) {
    @Sendable func unwrap(_ value: any Sendable) -> Wrapped { value as! Wrapped }

    self.init()
    if let describe = typed.describe {
      self.describe = { describe(unwrap($0)) }
    }
    if let equality = typed.equality {
      equals = { equality(unwrap($0), unwrap($1)) }
    }
    if let areEqual = typed.areEqual {
      rawEquals = { areEqual(unwrap($0), unwrap($1)) }
    }
    if let key = typed.hashKey {
      hashKey = { key(unwrap($0)) }
    }
    if let conversion = typed.conversionFrom {
      conversionFrom = { type in
        guard let convert = conversion(type) else { return nil }
        return { try convert(unwrap($0), $1) }
      }
    }
    if let conversion = typed.conversionTo {
      conversionTo = { type in
        guard let convert = conversion(type) else { return nil }
        return { try convert($0, $1) }
      }
    }
    extensionData = typed.extensionData
  }
}
