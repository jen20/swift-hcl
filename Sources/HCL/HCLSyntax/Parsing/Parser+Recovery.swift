import Cty

extension HCLSyntax.Parser {
  /// Turns on recovery mode without a recovery. A parser that knowingly
  /// leaves the peeker in a useless place uses it to leave out the errors
  /// that would follow.
  func setRecovery() {
    recovery = true
  }

  /// Reads tokens up to a token of type `end`, and gives that token. The
  /// peeker is then at the token after it.
  ///
  /// For a bracket, nested pairs of the bracket are skipped, so the peeker
  /// is left after the end of the current pair. This is a best effort, with
  /// strange results for badly nested brackets.
  @discardableResult
  func recover(_ end: TokenType) -> Token {
    let start = matchingBracket(for: end)
    recovery = true

    var nest = 0
    while true {
      let token = read()
      var type = token.type
      if end == .templateSequenceEnd && type == .templateControl {
        // Control and interpolation sequences both end with the same
        // token, so both count as openers here.
        type = .templateInterpolation
      }

      switch type {
      case start:
        nest += 1
      case end:
        if nest < 1 {
          return token
        }
        nest -= 1
      case .endOfFile:
        return token
      default:
        break
      }
    }
  }

  /// Reads tokens up to a pair of brackets that starts with `start`, and
  /// past the end of that pair. The peeker is then after the closing
  /// bracket, or at EOF if there is no such pair or it is not closed.
  ///
  /// - Precondition: `start` is a bracket.
  func recoverOver(_ start: TokenType) {
    guard let end = matchingBracket(for: start) else {
      preconditionFailure("the token type \(start) is not a bracket")
    }

    // Find the opening bracket first.
    while true {
      let type = read().type
      if type == start || type == .endOfFile {
        break
      }
    }

    // Then find the end of the pair.
    recover(end)
  }

  /// The bracket that matches the given one, or `nil` if the type is not a
  /// bracket. A template sequence counts as a pair of brackets.
  func matchingBracket(for type: TokenType) -> TokenType? {
    switch type {
    case .openBrace: .closeBrace
    case .openBracket: .closeBracket
    case .openParen: .closeParen
    case .openQuote: .closeQuote
    case .openHeredoc: .closeHeredoc

    case .closeBrace: .openBrace
    case .closeBracket: .openBracket
    case .closeParen: .openParen
    case .closeQuote: .openQuote
    case .closeHeredoc: .openHeredoc

    case .templateControl: .templateSequenceEnd
    case .templateInterpolation: .templateSequenceEnd
    // Ambiguous, but recover(_:) expects the interpolation.
    case .templateSequenceEnd: .templateInterpolation

    default: nil
    }
  }
}
