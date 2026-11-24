extension CtyType {
  /// A new capsule type, whose values carry Swift values of the native
  /// type through the cty type system.
  ///
  /// Capsule types compare by identity: each call makes a different type,
  /// even with the same name and native type. The name is the friendly
  /// name of the type, usually a short lowercase name for the users of the
  /// application.
  ///
  /// A capsule value supports no operation but equality, which by default
  /// is the identity of the encapsulated object (see
  /// ``CtyValue/capsule(_:_:)``). No cty operation makes a capsule type, so
  /// an application that never makes one never gets one.
  package static func capsule<Native: Sendable>(_ name: String, _ nativeType: Native.Type)
    -> CtyType
  {
    CtyType(.capsule(CapsuleTypeNode(name: name, nativeType: nativeType, operations: nil)))
  }

  /// A new capsule type, as ``capsule(_:_:)`` makes, with its own
  /// implementations of some operations.
  ///
  /// - Precondition: `operations` has ``CtyCapsuleOperations/rawEquals`` if it has
  ///   ``CtyCapsuleOperations/equals``.
  package static func capsule<Native: Sendable>(
    _ name: String, _ nativeType: Native.Type, operations: CtyCapsuleOperations
  ) -> CtyType {
    operations.assertValid()
    return CtyType(
      .capsule(CapsuleTypeNode(name: name, nativeType: nativeType, operations: operations)))
  }

  /// Whether the type is a capsule type.
  package var isCapsuleType: Bool {
    if case .capsule = storage { return true }
    return false
  }

  /// The node of a capsule type, or a stop with `message`.
  func capsuleNode(_ message: String) -> CapsuleTypeNode {
    guard case .capsule(let node) = storage else { preconditionFailure(message) }
    return node
  }

  /// The native type of the values of a capsule type.
  ///
  /// - Precondition: The type is a capsule type.
  package var encapsulatedType: any Sendable.Type {
    capsuleNode("not a capsule type").nativeType
  }
}

/// The identity and the data of a capsule type.
///
/// It is a class because a capsule type is equal only to itself.
final class CapsuleTypeNode: Sendable {
  let name: String
  let nativeType: any Sendable.Type
  /// The operations, or `nil` for a type that ``CtyType/capsule(_:_:)``
  /// made.
  let operations: CtyCapsuleOperations?
  /// Whether a value is of the native type.
  let isNative: @Sendable (any Sendable) -> Bool
  /// The value as the native type, or `nil` if it is of another type.
  /// The Codable bridge and the JSON decoding of a capsule value use it.
  let asNative: @Sendable (Any) -> (any Sendable)?

  init<Native: Sendable>(name: String, nativeType: Native.Type, operations: CtyCapsuleOperations?) {
    self.name = name
    self.nativeType = nativeType
    self.operations = operations
    self.isNative = { $0 is Native }
    self.asNative = { $0 as? Native }
  }
}
