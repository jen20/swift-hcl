/// The header of a kind of block in a schema: its type name and the names
/// of its labels.
public struct HCLBlockHeaderSchema: Hashable, Sendable {
  /// The block type name, such as `resource`.
  public var type: String

  /// The names of the labels, one for each label that the block must have.
  public var labelNames: [String]

  /// A block header schema from its type name and label names.
  public init(type: String, labelNames: [String] = []) {
    self.type = type
    self.labelNames = labelNames
  }
}

/// An attribute in a schema: its name and whether it is required.
public struct HCLAttributeSchema: Hashable, Sendable {
  /// The attribute name.
  public var name: String

  /// Whether the body must have the attribute.
  public var isRequired: Bool

  /// An attribute schema from its name and whether it is required.
  public init(name: String, isRequired: Bool = false) {
    self.name = name
    self.isRequired = isRequired
  }
}

/// A schema: the attributes and blocks that a body can contain, one level
/// deep.
public struct HCLBodySchema: Hashable, Sendable {
  /// The attributes.
  public var attributes: [HCLAttributeSchema]

  /// The kinds of blocks.
  public var blocks: [HCLBlockHeaderSchema]

  /// A schema from its attributes and kinds of blocks.
  public init(attributes: [HCLAttributeSchema] = [], blocks: [HCLBlockHeaderSchema] = []) {
    self.attributes = attributes
    self.blocks = blocks
  }
}
