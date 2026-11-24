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

    /// Appends a node with the content as an item.
    @discardableResult
    func appendItem(_ content: Node) -> NodeCell {
      let node = children.append(content)
      addItem(node)
      return node
    }

    /// Appends the node, which must not be in a list, as an item.
    @discardableResult
    func appendItemNode(_ node: NodeCell) -> NodeCell {
      node.assertUnattached()
      children.appendNode(node)
      addItem(node)
      return node
    }

    /// Removes all the content of the body.
    public func clear() {
      children.clear()
      items.clear()
      attributeNodes.removeAll()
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

    /// Renames the attribute named `fromName` to `toName`. Does nothing if
    /// there is no attribute named `fromName`, or if there is already an
    /// attribute named `toName`.
    ///
    /// Returns whether the attribute was renamed.
    @discardableResult
    public func renameAttribute(named fromName: String, to toName: String) -> Bool {
      guard let node = attributeNode(named: fromName), attributeNode(named: toName) == nil else {
        return false
      }
      attributeNodes[Array(fromName.utf8)] = nil
      node.content(as: Attribute.self).setName(toName)
      attributeNodes[Array(toName.utf8)] = node
      return true
    }

    /// Removes one newline before the block, if it can. It never removes
    /// the newline at the end of an attribute or a block before it.
    ///
    /// With ``remove(_:)``, it undoes ``appendNewline()`` and
    /// ``appendBlock(type:labels:)``.
    ///
    /// Returns whether it removed a newline.
    @discardableResult
    public func removeNewline(before block: Block) -> Bool {
      for node in items.unordered where node.content === block {
        guard let before = node.before else {
          return false
        }
        // Only a node of unstructured tokens can lose a newline. The
        // structured content before, such as an attribute, keeps the
        // newline that ends it.
        guard let tokens = (before.content as? TokenList)?.content else {
          continue
        }
        if tokens.count == 1 {
          if tokens[0].type == .newline {
            items.remove(before)
            before.detach()
            return true
          }
        } else if tokens.count > 1 {
          if tokens[tokens.count - 1].type == .newline {
            before.replaceWith(TokenList(TokenSequence(tokens.dropLast())))
            return true
          }
        }
      }
      return false
    }

    /// Removes the block from the body, if the body has it.
    ///
    /// Returns whether it removed the block.
    @discardableResult
    public func remove(_ block: Block) -> Bool {
      for node in items.unordered where node.content === block {
        node.detach()
        items.remove(node)
        return true
      }
      return false
    }

    /// Replaces the expression of the attribute with the name, or appends
    /// a new attribute to the end of the body. The expression must not be
    /// in the tree.
    ///
    /// Returns the attribute that changed or was added.
    @discardableResult
    public func setAttribute(_ name: String, expression: Expression) -> Attribute {
      if let existing = attribute(named: name) {
        existing.expressionNode = existing.expressionNode!.replaceWith(expression)
        return existing
      }
      let attribute = Attribute(name: name, expression: expression)
      appendItem(attribute)
      return attribute
    }

    /// Replaces the expression of the attribute with the name, or appends
    /// a new attribute to the end of the body, with the tokens as they are
    /// as the expression.
    ///
    /// The tokens are not checked, as in ``Expression/init(rawTokens:)``.
    /// Prefer ``setAttribute(_:value:)`` or ``setAttribute(_:traversal:)``.
    ///
    /// Returns the attribute that changed or was added.
    @discardableResult
    public func setAttribute(_ name: String, rawTokens tokens: TokenSequence) -> Attribute {
      setAttribute(name, expression: Expression(rawTokens: tokens))
    }

    /// Replaces the expression of the attribute with the name, or appends
    /// a new attribute to the end of the body, with the value as a literal.
    /// Use ``setAttribute(_:traversal:)`` for a reference to a variable.
    ///
    /// Returns the attribute that changed or was added.
    ///
    /// - Throws: A `CtyPathError` if source code cannot represent the value.
    ///   See ``TokenSequence/init(literal:)``.
    @discardableResult
    public func setAttribute(
      _ name: String, value: CtyValue
    ) throws(CtyPathError) -> Attribute {
      setAttribute(name, expression: try Expression(literal: value))
    }

    /// Replaces the expression of the attribute with the name, or appends
    /// a new attribute to the end of the body, with the traversal. Use ``setAttribute(_:value:)`` for a literal.
    ///
    /// Returns the attribute that changed or was added.
    @discardableResult
    public func setAttribute(_ name: String, traversal: HCLTraversal) -> Attribute {
      setAttribute(name, expression: Expression(traversal))
    }

    /// Removes the attribute with the name.
    ///
    /// Returns the attribute that it removed, or nil if there was none.
    @discardableResult
    public func removeAttribute(named name: String) -> Attribute? {
      guard let node = attributeNode(named: name) else {
        return nil
      }
      node.detach()
      items.remove(node)
      attributeNodes[Array(name.utf8)] = nil
      return node.content as? Attribute
    }

    /// Appends the block, which must not be in a body, to the end of the
    /// body.
    public func append(_ block: Block) {
      appendItem(block)
    }

    /// Appends a new block with the type name and the labels to the end of
    /// the body.
    @discardableResult
    public func appendBlock(type typeName: String, labels: [String] = []) -> Block {
      let block = Block(type: typeName, labels: labels)
      appendItem(block)
      return block
    }

    /// Appends a newline to the end of the body, often to separate groups
    /// of content.
    public func appendNewline() {
      appendUnstructuredTokens([Token(type: .newline, bytes: [UInt8(ascii: "\n")])])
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
