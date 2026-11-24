extension HCLSyntax {
  /// The token reader of the parser: it skips comments, and skips newlines
  /// where the innermost bracket does not care about them.
  struct Peeker {
    var tokens: [Token]
    var nextIndex = 0
    var includeComments: Bool
    var includeNewlinesStack: [Bool] = [true]

    init(_ tokens: [Token], includeComments: Bool) {
      self.tokens = tokens
      self.includeComments = includeComments
    }

    func peek() -> Token {
      nextToken().token
    }

    mutating func read() -> Token {
      let (token, nextIndex) = nextToken()
      self.nextIndex = nextIndex
      return token
    }

    var nextRange: HCLRange {
      peek().range
    }

    var prevRange: HCLRange {
      if nextIndex == 0 {
        return nextRange
      }
      return tokens[nextIndex - 1].range
    }

    private func nextToken() -> (token: Token, nextIndex: Int) {
      var index = nextIndex
      while index < tokens.count {
        let token = tokens[index]
        switch token.type {
        case .comment where !includeComments:
          // A single-line comment, which starts with # or //, takes the
          // newline that ends it into its bytes. Without comments, such a
          // comment reads as a newline, so that newline-terminated body
          // items still parse. The range is the whole comment.
          if includingNewlines, token.bytes.last == UInt8(ascii: "\n") {
            let newline = Token(
              type: .newline, bytes: token.bytes[(token.bytes.endIndex - 1)...],
              range: token.range)
            return (newline, index + 1)
          }
          index += 1
          continue
        case .newline where !includingNewlines:
          index += 1
          continue
        default:
          return (token, index + 1)
        }
      }
      // Past the end, keep giving the EOF token.
      return (tokens[tokens.count - 1], tokens.count)
    }

    private var includingNewlines: Bool {
      includeNewlinesStack[includeNewlinesStack.count - 1]
    }

    mutating func pushIncludeNewlines(_ include: Bool) {
      includeNewlinesStack.append(include)
    }

    @discardableResult
    mutating func popIncludeNewlines() -> Bool {
      includeNewlinesStack.removeLast()
    }

    /// Stops the program if the parser left anything on the newlines stack,
    /// because that means a bug in the parser.
    func assertInitialNewlineMode() {
      precondition(
        includeNewlinesStack.count == 1,
        "the parser did not restore the newline mode: \(includeNewlinesStack)")
    }
  }
}
