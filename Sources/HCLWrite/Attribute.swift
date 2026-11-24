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

    /// The comments on the lines just before the attribute.
    public var leadComments: TokenSequence {
      leadCommentsNode!.content.tokens
    }

    /// The comment after the attribute on its line.
    public var lineComments: TokenSequence {
      lineCommentsNode!.content.tokens
    }

    /// The name of the attribute.
    public var name: String { nameNode!.content(as: Identifier.self).name }

    /// The bytes of the name.
    var nameBytes: [UInt8] { nameNode!.content(as: Identifier.self).token.bytes }

    /// The expression of the attribute.
    public var expression: Expression {
      expressionNode!.content(as: Expression.self)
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
