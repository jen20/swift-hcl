import HCL

extension HCLWrite {
  /// An attribute definition in a body: a name, an expression, and the
  /// comments around them.
  public final class Attribute: Node {
    var leadCommentsNode: NodeCell?
    var nameNode: NodeCell?
    var expressionNode: NodeCell?
    var lineCommentsNode: NodeCell?

    override init() {}

    /// A new attribute with the name and the expression, which must not be
    /// in the tree.
    convenience init(name: String, expression: Expression) {
      self.init()
      expression.assertUnattached()
      leadCommentsNode = children.append(Comments([]))
      nameNode = children.append(Identifier(HCLWrite.newIdentifierToken(name)))
      children.appendUnstructuredTokens([Token(type: .equal, bytes: [UInt8(ascii: "=")])])
      expressionNode = children.append(expression)
      lineCommentsNode = children.append(Comments([]))
      children.appendUnstructuredTokens([Token(type: .newline, bytes: [UInt8(ascii: "\n")])])
    }

    /// The comments on the lines just before the attribute.
    public var leadComments: TokenSequence {
      leadCommentsNode!.content.tokens
    }

    /// The comment after the attribute on its line.
    public var lineComments: TokenSequence {
      lineCommentsNode!.content.tokens
    }

    /// The name of the attribute. To change it, use
    /// ``Body/renameAttribute(named:to:)``.
    public var name: String { nameNode!.content(as: Identifier.self).name }

    /// The bytes of the name.
    var nameBytes: [UInt8] { nameNode!.content(as: Identifier.self).token.bytes }

    /// The expression of the attribute.
    public var expression: Expression {
      expressionNode!.content(as: Expression.self)
    }

    /// Changes the name of the attribute.
    func setName(_ name: String) {
      nameNode = nameNode!.replaceWith(Identifier(HCLWrite.newIdentifierToken(name)))
    }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      for node in [leadCommentsNode, nameNode, expressionNode, lineCommentsNode] {
        if let node { stack.append(node) }
      }
      leadCommentsNode = nil
      nameNode = nil
      expressionNode = nil
      lineCommentsNode = nil
    }
  }
}
