import Cty
import HCL

extension HCLWrite {
  /// A block in a body: a type name, labels, and a body in braces.
  public final class Block: Node {
    var leadCommentsNode: NodeCell?
    var typeNameNode: NodeCell?
    var labelsNode: NodeCell?
    var openNode: NodeCell?
    var bodyNode: NodeCell?
    var closeNode: NodeCell?

    override init() {}

    /// A new empty block with the type name and the labels. A change to
    /// its ``body`` adds content between the braces.
    public convenience init(type typeName: String, labels: [String] = []) {
      self.init()
      leadCommentsNode = children.append(Comments([]))
      typeNameNode = children.append(Identifier(HCLWrite.newIdentifierToken(typeName)))
      labelsNode = children.append(BlockLabels(labels))
      openNode = children.appendUnstructuredTokens([
        Token(type: .openBrace, bytes: [UInt8(ascii: "{")]),
        Token(type: .newline, bytes: [UInt8(ascii: "\n")]),
      ])
      bodyNode = children.append(Body())
      closeNode = children.appendUnstructuredTokens([
        Token(type: .closeBrace, bytes: [UInt8(ascii: "}")]),
        Token(type: .newline, bytes: [UInt8(ascii: "\n")]),
      ])
    }

    /// The body between the braces of the block. A change to this body
    /// changes the tokens between the braces.
    public var body: Body {
      bodyNode!.content(as: Body.self)
    }

    /// The comments on the lines just before the block.
    public var leadComments: TokenSequence {
      leadCommentsNode!.content.tokens
    }

    /// The type name of the block. Setting it changes the type name in the
    /// tree.
    public var type: String {
      get {
        typeNameNode!.content(as: Identifier.self).name
      }
      set {
        typeNameNode = typeNameNode!.replaceWith(Identifier(HCLWrite.newIdentifierToken(newValue)))
      }
    }

    /// The labels of the block. Setting them replaces all the old labels
    /// with the new ones, in the quoted form.
    public var labels: [String] {
      get { labelsObject.current() }
      set { labelsObject.replace(newValue) }
    }

    /// The content of the labels node. The public API gets and sets labels
    /// only through the block, as `HCLBlock` does.
    var labelsObject: BlockLabels {
      labelsNode!.content(as: BlockLabels.self)
    }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      for node in [leadCommentsNode, typeNameNode, labelsNode, openNode, bodyNode, closeNode] {
        if let node { stack.append(node) }
      }
      leadCommentsNode = nil
      typeNameNode = nil
      labelsNode = nil
      openNode = nil
      bodyNode = nil
      closeNode = nil
    }
  }

  /// The labels of a block.
  final class BlockLabels: Node {
    var items = NodeSet()

    /// Labels with no content, for the parser to fill.
    override init() {}

    convenience init(_ labels: [String]) {
      self.init()
      replace(labels)
    }

    /// Replaces all the labels with new labels in the quoted form.
    func replace(_ labels: [String]) {
      children.clear()
      items.clear()
      for label in labels {
        // A new label is always quoted, the idiomatic form. HCL 2 accepts
        // the unquoted form only for compatibility with HCL 1.
        let node = children.append(Quoted(HCLWrite.quotedStringTokens(label)))
        items.add(node)
      }
    }

    /// The labels as strings. A label that is not a valid name or string
    /// literal is left out.
    func current() -> [String] {
      var names: [String] = []
      names.reserveCapacity(items.count)
      for label in items.list() {
        switch label.content {
        case let identifier as Identifier:
          if identifier.token.type == .identifier {
            names.append(identifier.name)
          }
        case let quoted as Quoted:
          let tokens = quoted.tokens
          if tokens.count == 3 && tokens[0].type == .openQuote && tokens[1].type == .quotedLiteral
            && tokens[2].type == .closeQuote
          {
            // The literal can have escape sequences. A label with an
            // invalid literal does not match any name.
            if let label = tokens[1].asHCLSyntax().decodedString, !label.diagnostics.hasErrors {
              names.append(label.value)
            }
          } else if tokens.count == 2 && tokens[0].type == .openQuote
            && tokens[1].type == .closeQuote
          {
            names.append("")
          }
        default:
          break
        }
      }
      return names
    }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      items.takeChildren(into: &stack)
    }
  }
}
