extension HCLJSON {
  /// Reads tokens in order. A read of the EOF token does not move past it.
  struct Peeker {
    private let tokens: [Token]
    private var position = 0

    init(_ tokens: [Token]) {
      self.tokens = tokens
    }

    func peek() -> Token {
      tokens[position]
    }

    mutating func read() -> Token {
      let token = tokens[position]
      if token.type != .endOfFile {
        position += 1
      }
      return token
    }
  }
}
