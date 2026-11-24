/// A cty type: the description of a set of values.
///
/// Types are values: compare them with `==`. A type prints as an
/// HCL type expression, such as `list(string)`.
public struct CtyType: Hashable, Sendable {
  /// The implementation of the type.
  enum Storage: Sendable {
    case primitive(PrimitiveKind)
    case dynamic
    case list(TypeNode)
    case map(TypeNode)
    case set(TypeNode)
    case object(TypeNode)
    case tuple(TypeNode)
    case capsule(CapsuleTypeNode)
  }

  let storage: Storage

  init(_ storage: Storage) {
    self.storage = storage
  }

  /// The node that holds the types in a compound type, or `nil`.
  var node: TypeNode? {
    switch storage {
    case .list(let node), .map(let node), .set(let node), .object(let node), .tuple(let node):
      node
    case .primitive, .dynamic, .capsule:
      nil
    }
  }

  /// The types directly in the type: the element type of a collection, the
  /// element types of a tuple, or the attribute types of an object in the
  /// order of their names.
  var children: [CtyType] {
    node?.types ?? []
  }

  /// Whether two types are exactly the same type.
  public static func == (lhs: CtyType, rhs: CtyType) -> Bool {
    var pairs = [(lhs, rhs)]
    while let (a, b) = pairs.popLast() {
      switch (a.storage, b.storage) {
      case (.primitive(let x), .primitive(let y)):
        if x != y { return false }
      case (.dynamic, .dynamic):
        continue
      case (.list(let x), .list(let y)), (.map(let x), .map(let y)), (.set(let x), .set(let y)),
        (.tuple(let x), .tuple(let y)):
        if x === y { continue }
        if x.structureHash != y.structureHash || x.types.count != y.types.count { return false }
        pairs.append(contentsOf: zip(x.types, y.types))
      case (.object(let x), .object(let y)):
        if x === y { continue }
        if x.structureHash != y.structureHash { return false }
        if x.attributeNames != y.attributeNames || x.optional != y.optional { return false }
        pairs.append(contentsOf: zip(x.types, y.types))
      case (.capsule(let x), .capsule(let y)):
        // Capsule types compare by identity.
        if x !== y { return false }
      default:
        return false
      }
    }
    return true
  }

  /// Hashes the type, so that equal types have equal hashes.
  public func hash(into hasher: inout Hasher) {
    hasher.combine(shallowHash)
  }

  /// A hash of the type that each node computes once, from the hashes of
  /// its children, so that it takes no walk.
  var shallowHash: Int {
    var hasher = Hasher()
    switch storage {
    case .primitive(let primitive):
      hasher.combine(0)
      hasher.combine(primitive)
    case .dynamic:
      hasher.combine(1)
    case .list(let node):
      hasher.combine(2)
      hasher.combine(node.structureHash)
    case .map(let node):
      hasher.combine(3)
      hasher.combine(node.structureHash)
    case .set(let node):
      hasher.combine(4)
      hasher.combine(node.structureHash)
    case .object(let node):
      hasher.combine(5)
      hasher.combine(node.structureHash)
    case .tuple(let node):
      hasher.combine(6)
      hasher.combine(node.structureHash)
    case .capsule(let node):
      hasher.combine(7)
      hasher.combine(ObjectIdentifier(node))
    }
    return hasher.finalize()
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

  /// The two styles of friendly name. The name of a compound type uses
  /// the same mode for its parts.
  enum FriendlyNameMode {
    case type
    case constraint
  }

  func friendlyName(mode: FriendlyNameMode) -> String {
    // Only collection types put the name of another type in their name, so
    // the name is a chain of collection prefixes.
    var name = ""
    var type = self
    while true {
      let prefix: String
      switch type.storage {
      case .primitive(let primitive): return name + primitive.friendlyName
      case .dynamic: return name + (mode == .constraint ? "any type" : "dynamic")
      case .object: return name + "object"
      case .tuple: return name + "tuple"
      case .capsule(let node): return name + node.name
      case .list: prefix = "list of "
      case .map: prefix = "map of "
      case .set: prefix = "set of "
      }
      name += prefix
      type = type.children[0]
      if mode == .constraint && type == .dynamic {
        return name + "any single type"
      }
    }
  }

  /// Whether the type is the dynamic type or a compound type that
  /// contains it.
  public var hasDynamicTypes: Bool {
    var stack = [self]
    while let type = stack.popLast() {
      switch type.storage {
      case .dynamic: return true
      case .primitive, .capsule: continue
      case .list, .map, .set, .object, .tuple: stack.append(contentsOf: type.children)
      }
    }
    return false
  }

  /// The type with each object type in it, at any depth, replaced by an
  /// object type that has no optional attributes.
  public func withoutOptionalAttributes() -> CtyType {
    rebuilt { type, children in
      switch type.storage {
      case .dynamic, .primitive, .capsule: type
      case .list: .list(children[0])
      case .map: .map(children[0])
      case .set: .set(children[0])
      case .tuple: .tuple(children)
      case .object(let node):
        // A new object type without the list of optional attributes is a
        // concrete object type that requires all of the attributes.
        CtyType(
          .object(TypeNode(attributeNames: node.attributeNames, types: children, optional: [])))
      }
    }
  }

  /// The type built again from the bottom up: `build` gets each type, with
  /// its children built already, and gives the new type.
  ///
  /// It walks with a stack on the heap, so it works at any depth.
  func rebuilt(_ build: (CtyType, [CtyType]) -> CtyType) -> CtyType {
    struct Frame {
      let type: CtyType
      let children: [CtyType]
      var built: [CtyType] = []
    }
    var frames = [Frame(type: self, children: children)]
    while true {
      let top = frames.count - 1
      if frames[top].built.count < frames[top].children.count {
        let child = frames[top].children[frames[top].built.count]
        frames.append(Frame(type: child, children: child.children))
        continue
      }
      let frame = frames.removeLast()
      let result = build(frame.type, frame.built)
      if frames.isEmpty { return result }
      frames[frames.count - 1].built.append(result)
    }
  }
}

/// The node of a compound type: the element type of a collection type, the
/// element types of a tuple type, or the attributes of an object type.
///
/// It is a class so that a recursive type can hold it, and its children can be
/// in release slots.
final class TypeNode: Sendable {
  /// The child types. For an object type, they are in the order of
  /// ``attributeNames``.
  var types: [CtyType] { typeSlot.value }

  /// The storage of ``types``, whose release does not recurse.
  private let typeSlot: ReleaseSlot<[CtyType]>

  /// The attribute names of an object type, in the byte order of their
  /// UTF-8.
  let attributeNames: [String]

  /// The index in ``types`` of each attribute.
  let attributeIndex: [String: Int]

  /// The names of the optional attributes of an object type.
  let optional: Set<String>

  /// A hash of the content of the node, from the hashes of the children.
  /// Equal nodes have equal hashes, so `==` on types stops at the first
  /// pair of nodes whose hashes differ, without a walk to the bottom.
  let structureHash: Int

  init(types: [CtyType]) {
    self.typeSlot = ReleaseSlot(types)
    self.attributeNames = []
    self.attributeIndex = [:]
    self.optional = []
    self.structureHash = TypeNode.hash(attributeNames: [], types: types, optional: [])
  }

  /// A node for an object type. The names must be normalized and sorted.
  init(attributeNames: [String], types: [CtyType], optional: Set<String>) {
    self.typeSlot = ReleaseSlot(types)
    self.attributeNames = attributeNames
    self.attributeIndex = Dictionary(
      uniqueKeysWithValues: attributeNames.enumerated().map { ($1, $0) })
    self.optional = optional
    self.structureHash = TypeNode.hash(
      attributeNames: attributeNames, types: types, optional: optional)
  }

  private static func hash(attributeNames: [String], types: [CtyType], optional: Set<String>)
    -> Int
  {
    var hasher = Hasher()
    hasher.combine(attributeNames)
    hasher.combine(optional)
    hasher.combine(types.count)
    for type in types { hasher.combine(type.shallowHash) }
    return hasher.finalize()
  }
}
