extension CtyType {
  /// Whether the type is a collection type: a list, map or set type.
  package var isCollectionType: Bool {
    switch storage {
    case .list, .map, .set: true
    default: false
    }
  }

  /// The element type of a collection type.
  ///
  /// - Precondition: The type is a collection type.
  package var elementType: CtyType {
    switch storage {
    case .list(let node), .map(let node), .set(let node): node.types[0]
    default: preconditionFailure("not a collection type")
    }
  }

  /// The list type with the given element type.
  ///
  /// Each element type makes a different list type. List types are
  /// collection types.
  public static func list(_ elementType: CtyType) -> CtyType {
    CtyType(.list(TypeNode(types: [elementType])))
  }

  /// Whether the type is a list type, of any element type.
  package var isListType: Bool {
    if case .list = storage { return true }
    return false
  }

  /// The element type if the type is a list type, or `nil`.
  package var listElementType: CtyType? {
    if case .list(let node) = storage { return node.types[0] }
    return nil
  }

  /// The map type with the given element type.
  ///
  /// Each element type makes a different map type. Map types are
  /// collection types.
  public static func map(_ elementType: CtyType) -> CtyType {
    CtyType(.map(TypeNode(types: [elementType])))
  }

  /// Whether the type is a map type, of any element type.
  package var isMapType: Bool {
    if case .map = storage { return true }
    return false
  }

  /// The element type if the type is a map type, or `nil`.
  package var mapElementType: CtyType? {
    if case .map(let node) = storage { return node.types[0] }
    return nil
  }

  /// The set type with the given element type.
  ///
  /// Each element type makes a different set type. Set types are
  /// collection types.
  public static func set(_ elementType: CtyType) -> CtyType {
    CtyType(.set(TypeNode(types: [elementType])))
  }

  /// Whether the type is a set type, of any element type.
  package var isSetType: Bool {
    if case .set = storage { return true }
    return false
  }

  /// The element type if the type is a set type, or `nil`.
  package var setElementType: CtyType? {
    if case .set(let node) = storage { return node.types[0] }
    return nil
  }
}
