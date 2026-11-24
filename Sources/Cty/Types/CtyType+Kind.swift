extension CtyType {
  /// The form of a type, with the types that it is made of.
  ///
  /// Use a `switch` over ``CtyType/kind-swift.property`` to examine a type:
  ///
  /// ```swift
  /// switch type.kind {
  /// case .list(let element), .set(let element):
  ///   print("a sequence of \(element.friendlyName)")
  /// case .object(let object):
  ///   print(object.attributes.keys.sorted())
  /// default:
  ///   print(type.friendlyName)
  /// }
  /// ```
  public enum Kind: Hashable, Sendable {
    /// The Boolean type.
    case bool
    /// The number type.
    case number
    /// The string type.
    case string
    /// The dynamic type, which stands for a type that is not known.
    case dynamic
    /// A list type, with its element type.
    case list(CtyType)
    /// A set type, with its element type.
    case set(CtyType)
    /// A map type, with its element type.
    case map(CtyType)
    /// A tuple type, with the type of each element.
    case tuple([CtyType])
    /// An object type, with its attributes.
    case object(ObjectType)
    /// A capsule type, with its description.
    case capsule(CapsuleType)
  }

  /// The form of the type, with the types that it is made of.
  public var kind: Kind {
    switch storage {
    case .primitive(.bool): .bool
    case .primitive(.number): .number
    case .primitive(.string): .string
    case .dynamic: .dynamic
    case .list(let node): .list(node.types[0])
    case .set(let node): .set(node.types[0])
    case .map(let node): .map(node.types[0])
    case .tuple(let node): .tuple(node.types)
    case .object(let node): .object(ObjectType(node: node))
    case .capsule(let node): .capsule(CapsuleType(node: node))
    }
  }

  /// Whether the type is the Boolean, number or string type.
  var isPrimitive: Bool {
    if case .primitive = storage { true } else { false }
  }

  /// The attributes of an object type.
  public struct ObjectType: Hashable, Sendable {
    let node: TypeNode

    /// The type of each attribute, by name.
    public var attributes: [String: CtyType] {
      Dictionary(uniqueKeysWithValues: zip(node.attributeNames, node.types))
    }

    /// The names of the attributes, in the byte order of their UTF-8.
    public var attributeNames: [String] {
      node.attributeNames
    }

    /// The types of the attributes, in the order of ``attributeNames``.
    var attributeTypes: [CtyType] {
      node.types
    }

    /// The attributes, in the order of ``attributeNames``.
    package var sortedAttributes: [(name: String, type: CtyType)] {
      Array(zip(node.attributeNames, node.types))
    }

    /// The names of the attributes that a conversion to the type can leave
    /// out.
    public var optionalAttributes: Set<String> {
      node.optional
    }

    /// The type of the attribute with the given name, or `nil` if the type
    /// has no such attribute.
    public subscript(name: String) -> CtyType? {
      node.attributeIndex[CtyValue.normalizedString(name)].map { node.types[$0] }
    }

    /// Whether two object types have the same attributes, of which the same
    /// ones are optional.
    public static func == (lhs: ObjectType, rhs: ObjectType) -> Bool {
      CtyType(.object(lhs.node)) == CtyType(.object(rhs.node))
    }

    /// Hashes the attributes.
    public func hash(into hasher: inout Hasher) {
      hasher.combine(node.structureHash)
    }
  }

  /// The description of a capsule type.
  ///
  /// Two capsule types are equal only if one call made both.
  public struct CapsuleType: Hashable, Sendable {
    let node: CapsuleTypeNode

    /// The friendly name of the type.
    public var name: String {
      node.name
    }

    /// The Swift type of the values in the capsule.
    public var nativeType: any Sendable.Type {
      node.nativeType
    }

    var operations: CtyCapsuleOperations? {
      node.operations
    }

    /// Whether the two are the same capsule type.
    public static func == (lhs: CapsuleType, rhs: CapsuleType) -> Bool {
      lhs.node === rhs.node
    }

    /// Hashes the identity of the type.
    public func hash(into hasher: inout Hasher) {
      hasher.combine(ObjectIdentifier(node))
    }
  }
}
