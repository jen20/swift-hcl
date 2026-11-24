extension CtyType {
  /// The object type with the given attribute types.
  ///
  /// The attribute names are normalized as strings are: to Unicode
  /// Normalization Form C.
  public static func object(_ attributeTypes: [String: CtyType]) -> CtyType {
    object(attributeTypes, optional: [])
  }

  /// The object type with the given attribute types, of which some are
  /// optional.
  ///
  /// Optional attributes matter only when the object type is the target of
  /// a type conversion. A value of an object type always has a value for
  /// each attribute, and a conversion sets an optional attribute that is
  /// not there to null.
  ///
  /// - Precondition: Each name in `optional` is an attribute.
  public static func object(_ attributeTypes: [String: CtyType], optional: Set<String>)
    -> CtyType
  {
    var normalized: [String: CtyType] = [:]
    normalized.reserveCapacity(attributeTypes.count)
    for (name, type) in attributeTypes {
      normalized[CtyValue.normalizedString(name)] = type
    }
    var optionalSet: Set<String> = []
    for name in optional {
      let name = CtyValue.normalizedString(name)
      precondition(
        normalized[name] != nil,
        "the optional attribute \(quoteString(name)) is not an attribute of the type")
      optionalSet.insert(name)
    }
    let sorted = normalized.sortedByUTF8()
    return CtyType(
      .object(
        TypeNode(
          attributeNames: sorted.map(\.key), types: sorted.map(\.value), optional: optionalSet)
      ))
  }

  /// The object type with no attributes.
  public static let emptyObject = CtyType.object([:])

  /// Whether the type is an object type, of any attributes.
  package var isObjectType: Bool {
    if case .object = storage { return true }
    return false
  }

  /// The node of an object type.
  private var objectNode: TypeNode {
    guard case .object(let node) = storage else {
      preconditionFailure("\(self) is not an object type")
    }
    return node
  }

  /// Whether the object type has an attribute with the given name, of any
  /// type.
  ///
  /// - Precondition: The type is an object type.
  package func hasAttribute(_ name: String) -> Bool {
    objectNode.attributeIndex[CtyValue.normalizedString(name)] != nil
  }

  /// The type of the attribute with the given name.
  ///
  /// - Precondition: The type is an object type with the attribute.
  package func attributeType(_ name: String) -> CtyType {
    let node = objectNode
    guard let index = node.attributeIndex[CtyValue.normalizedString(name)] else {
      preconditionFailure("\(self) has no attribute \(quoteString(name))")
    }
    return node.types[index]
  }

  /// The types of the attributes, by name.
  ///
  /// - Precondition: The type is an object type.
  package var attributeTypes: [String: CtyType] {
    let node = objectNode
    return Dictionary(uniqueKeysWithValues: zip(node.attributeNames, node.types))
  }

  /// The names of the optional attributes.
  ///
  /// - Precondition: The type is an object type.
  package var optionalAttributes: Set<String> {
    objectNode.optional
  }

  /// Whether the attribute with the given name is optional.
  ///
  /// - Precondition: The type is an object type with the attribute.
  package func isAttributeOptional(_ name: String) -> Bool {
    let node = objectNode
    let name = CtyValue.normalizedString(name)
    precondition(node.attributeIndex[name] != nil, "\(self) has no attribute \(quoteString(name))")
    return node.optional.contains(name)
  }
}
