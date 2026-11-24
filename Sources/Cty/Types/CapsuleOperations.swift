/// The operations that a capsule type implements itself.
///
/// Each operation is optional. A capsule type does not support an
/// operation that it does not implement.
package struct CtyCapsuleOperations: Sendable {
  /// The description of a capsule value. It gets the encapsulated value.
  package var describe: (@Sendable (any Sendable) -> String)?

  /// The cty equality of two encapsulated values, which must be a value of
  /// type bool.
  ///
  /// It gets only known, non-null values. If it is not set, the equality
  /// uses ``rawEquals``. That fallback suits only types that hold no cty
  /// values of their own. If it is set, ``rawEquals`` must be set too.
  package var equals: (@Sendable (any Sendable, any Sendable) -> CtyValue)?

  /// Whether two encapsulated values are the same, for raw equality.
  ///
  /// If it is not set, two values are the same if they encapsulate the
  /// same object.
  package var rawEquals: (@Sendable (any Sendable, any Sendable) -> Bool)?

  /// A key from which a set computes the hash of an encapsulated value.
  ///
  /// It must give equal keys for values that ``equals`` or ``rawEquals``
  /// finds equal. If it is not set, all values of the type go in one hash
  /// bucket of a set, which is correct but slow for large sets.
  package var hashKey: (@Sendable (any Sendable) -> String)?

  /// The conversion from a value of this capsule type to the given type,
  /// for ``CtyConversion``, or `nil` if there is none. The conversion gets
  /// the encapsulated value and the path of the value, for its errors.
  package var conversionFrom:
    (@Sendable (CtyType) -> (@Sendable (any Sendable, CtyPath) throws -> CtyValue)?)?

  /// The conversion to this capsule type from a value of the given type,
  /// for ``CtyConversion``, or `nil` if there is none. The conversion gets
  /// the value and its path, and gives the value to encapsulate.
  package var conversionTo:
    (@Sendable (CtyType) -> (@Sendable (CtyValue, CtyPath) throws -> any Sendable)?)?

  /// The data of an extension of the application for the given key, or
  /// `nil` if it does not know the key.
  ///
  /// The key should be of a type that the application owns.
  package var extensionData: (@Sendable (any Hashable & Sendable) -> (any Sendable)?)?

  /// The operations, each optional.
  package init(
    describe: (@Sendable (any Sendable) -> String)? = nil,
    equals: (@Sendable (any Sendable, any Sendable) -> CtyValue)? = nil,
    rawEquals: (@Sendable (any Sendable, any Sendable) -> Bool)? = nil,
    hashKey: (@Sendable (any Sendable) -> String)? = nil,
    conversionFrom: (
      @Sendable (CtyType) -> (@Sendable (any Sendable, CtyPath) throws -> CtyValue)?
    )? = nil,
    conversionTo: (
      @Sendable (CtyType) -> (@Sendable (CtyValue, CtyPath) throws -> any Sendable)?
    )? = nil,
    extensionData: (@Sendable (any Hashable & Sendable) -> (any Sendable)?)? = nil
  ) {
    self.describe = describe
    self.equals = equals
    self.rawEquals = rawEquals
    self.hashKey = hashKey
    self.conversionFrom = conversionFrom
    self.conversionTo = conversionTo
    self.extensionData = extensionData
  }

  func assertValid() {
    precondition(
      rawEquals != nil || equals == nil, "a capsule type with equality needs areEqual too")
  }
}

extension CtyType {
  /// The operations of a capsule type. A type that ``capsule(_:_:)`` made
  /// has none.
  ///
  /// - Precondition: The type is a capsule type.
  package var capsuleOperations: CtyCapsuleOperations {
    capsuleNode("not a capsule-typed value").operations ?? CtyCapsuleOperations()
  }

  /// The data of an extension of the application for the given key, from
  /// ``CtyCapsuleOperations/extensionData``, or `nil` if the type does not
  /// implement it or does not know the key.
  ///
  /// - Precondition: The type is a capsule type.
  package func capsuleExtensionData(_ key: any Hashable & Sendable) -> (any Sendable)? {
    capsuleOperations.extensionData?(key)
  }
}
