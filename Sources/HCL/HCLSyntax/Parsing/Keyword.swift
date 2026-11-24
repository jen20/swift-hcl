extension HCLSyntax {
  /// A keyword of the native syntax. The scanner reads a keyword as an
  /// identifier, and the parser decides from the place whether it is one.
  package enum Keyword: String, Sendable {
    case `for`
    case `in`
    case `if`
    case `else`
    case endif
    case endfor
  }
}

extension HCLSyntax.Token {
  /// The keyword that the token spells, or `nil`.
  package var keyword: HCLSyntax.Keyword? {
    type == .identifier ? HCLSyntax.Keyword(rawValue: text) : nil
  }
}
