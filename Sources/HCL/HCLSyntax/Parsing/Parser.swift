// The parser does not recurse on the system stack. Each function that can
// reach itself again returns a Trampoline, starts with `.later`, and goes on
// with `then` and `map` where it uses the result of a call.

import Cty

extension HCLSyntax {
  /// The parser of the native syntax.
  ///
  /// It is a class because the deferred steps of its trampolines capture it.
  final class Parser {
    var peeker: Peeker

    /// Whether any recovery happened. Then the parser leaves out errors
    /// about unexpected tokens, which are likely to come from a recovery
    /// that left the peeker in a wrong place.
    var recovery = false

    init(_ peeker: Peeker) {
      self.peeker = peeker
    }

    // Shortcuts to the methods of the peeker.

    func peek() -> Token { peeker.peek() }

    @discardableResult
    func read() -> Token { peeker.read() }

    var nextRange: HCLRange { peeker.nextRange }

    var prevRange: HCLRange { peeker.prevRange }

    func pushIncludeNewlines(_ include: Bool) { peeker.pushIncludeNewlines(include) }

    @discardableResult
    func popIncludeNewlines() -> Bool { peeker.popIncludeNewlines() }
  }

  /// An item of a body: an attribute or a block.
  enum BodyItem {
    case attribute(Attribute)
    case block(Block)
  }
}

extension HCLSyntax.Parser {
  typealias Token = HCLSyntax.Token
  typealias TokenType = HCLSyntax.TokenType
  typealias Body = HCLSyntax.Body
  typealias Block = HCLSyntax.Block
  typealias Attribute = HCLSyntax.Attribute
  typealias Expression = HCLSyntax.Expression
  typealias Parsed<Result> = Trampoline<HCLResult<Result>>
}
