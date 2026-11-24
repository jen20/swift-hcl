import Cty
import HCL

extension HCLWrite {
  /// A file of native syntax source, with its root body.
  public final class File: Node {
    /// The source that the parser read, or empty for a new file.
    let sourceBytes: [UInt8]

    /// The node of the root body.
    var bodyNode: NodeCell?

    /// A new file with no content, ready for calls that append to its
    /// body.
    public override init() {
      sourceBytes = []
      super.init()
      bodyNode = children.append(Body())
    }

    init(sourceBytes: [UInt8]) {
      self.sourceBytes = sourceBytes
    }

    /// The root body of the file, with the top-level attributes and blocks.
    public var body: Body {
      bodyNode!.content(as: Body.self)
    }

    /// The source of the tokens of the file, with any changes made through
    /// the tree. A simple formatting pass adjusts the spaces between the
    /// tokens first.
    public var bytes: [UInt8] {
      var tokens = self.tokens
      HCLWrite.format(&tokens)
      return tokens.bytes
    }

    /// The source of the file as text, in the layout of ``bytes``.
    public override var description: String { String(decoding: bytes, as: UTF8.self) }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      if let bodyNode {
        stack.append(bodyNode)
        self.bodyNode = nil
      }
    }
  }

  /// The lead or line comments of an attribute or a block.
  final class Comments: Node {
    let content: TokenSequence

    init(_ tokens: TokenSequence) {
      content = tokens
    }

    override var leafTokens: TokenSequence? { content }
  }

  /// A name: an attribute name, a block type, an unquoted label, or a step
  /// of a traversal.
  final class Identifier: Node {
    var token: Token

    init(_ token: Token) {
      self.token = token
    }

    override var leafTokens: TokenSequence? { [token] }

    var name: String { token.description }
  }

  /// A number literal in a traversal step.
  final class Number: Node {
    let token: Token

    init(_ token: Token) {
      self.token = token
    }

    override var leafTokens: TokenSequence? { [token] }
  }

  /// A quoted string literal.
  final class Quoted: Node {
    let content: TokenSequence

    init(_ tokens: TokenSequence) {
      content = tokens
    }

    override var leafTokens: TokenSequence? { content }

    /// The string of the literal, with its escape sequences decoded, or
    /// `nil` if it is a template.
    var value: String? {
      let (expression, diagnostics) = HCLSyntax.parseExpression(tokens.bytes, filename: "").pair
      if diagnostics.hasErrors {
        return nil
      }
      let (value, valueDiagnostics) = expression.evaluate().pair
      if valueDiagnostics.hasErrors || value.type != .string || !value.isKnown || value.isNull {
        return nil
      }
      return value.stringValue
    }
  }
}

// The edit tree is a graph of mutable reference types, which are not safe
// to share between concurrent tasks. This declaration makes that a compile
// error.
@available(*, unavailable)
extension HCLWrite.Node: Sendable {}
