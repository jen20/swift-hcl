/// A cty type: the description of a set of values.
///
/// Types are values: compare them with `==`. A type prints as an
/// HCL type expression, such as `string`.
public struct CtyType: Hashable, Sendable {
  /// The implementation of the type.
  enum Storage: Hashable, Sendable {
    case primitive(PrimitiveKind)
    case dynamic
  }

  let storage: Storage

  init(_ storage: Storage) {
    self.storage = storage
  }

  /// A human-friendly English name for the type, such as `string`.
  public var friendlyName: String {
    friendlyName(mode: .type)
  }

  /// A human-friendly English name for the type as a type constraint.
  ///
  /// It differs from ``friendlyName`` in that it calls the dynamic
  /// type "any type", not "dynamic". Use it to report that a value
  /// does not conform to an expected type constraint.
  public var friendlyNameForConstraint: String {
    friendlyName(mode: .constraint)
  }

  /// The two styles of friendly name.
  enum FriendlyNameMode {
    case type
    case constraint
  }

  func friendlyName(mode: FriendlyNameMode) -> String {
    switch storage {
    case .primitive(let primitive): primitive.friendlyName
    case .dynamic: mode == .constraint ? "any type" : "dynamic"
    }
  }
}
