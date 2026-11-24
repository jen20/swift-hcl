import Cty
import HCL

extension HCLWrite {
  /// The content of a file or of a block: attributes, blocks, and the
  /// tokens between them.
  public final class Body: Node {
    /// The nodes of the attributes and the blocks.
    private(set) var items = NodeSet()

    /// The nodes of the attributes by the bytes of their names. Names match
    /// by their bytes, so canonically equivalent names are different keys.
    private var attributeNodes: [[UInt8]: NodeCell] = [:]

    override init() {}

    private func addItem(_ node: NodeCell) {
      items.add(node)
      if let attribute = node.content as? Attribute {
        attributeNodes[attribute.nameBytes] = node
      }
    }

    /// Appends the node, which must not be in a list, as an item.
    @discardableResult
    func appendItemNode(_ node: NodeCell) -> NodeCell {
      node.assertUnattached()
      children.appendNode(node)
      addItem(node)
      return node
    }

    /// Appends tokens with no structure to the end of the body.
    public func appendUnstructuredTokens(_ tokens: TokenSequence) {
      children.append(TokenList(tokens))
    }

    /// The attributes of the body by name, in a new dictionary.
    public var attributes: [String: Attribute] {
      var result: [String: Attribute] = [:]
      for node in items.unordered {
        if let attribute = node.content as? Attribute {
          result[attribute.name] = attribute
        }
      }
      return result
    }

    /// The blocks of the body in order, in a new array.
    public var blocks: [Block] {
      items.list().compactMap { $0.content as? Block }
    }

    /// The attribute with the name, or nil if there is none.
    public func attribute(named name: String) -> Attribute? {
      attributeNode(named: name)?.content as? Attribute
    }

    /// The node of the attribute with the name, or nil if there is none.
    func attributeNode(named name: String) -> NodeCell? {
      attributeNodes[Array(name.utf8)]
    }

    /// The first block with the type name and the labels, or nil if there
    /// is none.
    public func firstBlock(type typeName: String, labels: [String] = []) -> Block? {
      blocks.first { $0.type == typeName && $0.labels == labels }
    }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      items.takeChildren(into: &stack)
      // `items` holds the same nodes, so these references need no place on
      // the stack. They must go, or no node would be uniquely referenced.
      attributeNodes.removeAll()
    }
  }
}
