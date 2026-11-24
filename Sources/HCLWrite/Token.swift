import HCL

extension HCLWrite {
  /// A sequence of bytes with a token type. Similar to `HCLSyntax.Token`,
  /// without source ranges that are not needed when generating code.
  ///
  /// The tokens that you give to the tree are a copy, so a later change to
  /// yours, or a format of the tree, does not change the other.
  public struct Token: Hashable, Sendable, CustomStringConvertible {
    /// The type of the token.
    public var type: HCLSyntax.TokenType

    /// The bytes of the token.
    public var bytes: [UInt8]

    /// The number of leading spaces before the token. The parser records this
    /// so edits preserve surrounding formatting; newly generated code always
    /// uses canonical spacing.
    public var spacesBefore: Int

    /// Creates a token.
    public init(type: HCLSyntax.TokenType, bytes: [UInt8], spacesBefore: Int = 0) {
      self.type = type
      self.bytes = bytes
      self.spacesBefore = spacesBefore
    }

    /// The text of the token, without the spaces before it.
    public var description: String { String(decoding: bytes, as: UTF8.self) }

    /// The token as an `HCLSyntax.Token` with no useful range, for code
    /// that the two token types share.
    func asHCLSyntax() -> HCLSyntax.Token {
      HCLSyntax.Token(type: type, bytes: bytes[...], range: HCLRange(filename: "<invalid>"))
    }
  }

  /// A leaf node that is a sequence of tokens with no structure.
  final class TokenList: Node {
    var content: TokenSequence

    init(_ tokens: TokenSequence) {
      content = tokens
    }

    override var leafTokens: TokenSequence? { content }
  }

  static func newIdentifierToken(_ name: String) -> Token {
    Token(type: .identifier, bytes: Array(name.utf8))
  }
}
