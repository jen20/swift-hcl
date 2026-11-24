import HCL

extension HCLWrite {
  /// Changes the spaces before the tokens to the canonical layout.
  ///
  /// Formatting is a multi-pass process:
  /// - adjust the leading space on each line to create appropriate
  ///   indentation
  /// - adjust spaces between tokens in a single cell using a set of rules
  /// - adjust the leading space in the "assign" and "comment" cells on each
  ///   line to vertically align with neighboring lines.
  ///
  /// Formatting changes only `spacesBefore`.
  static func format(_ tokens: inout TokenSequence) {
    let lines = linesForFormat(tokens)
    formatIndent(lines, &tokens)
    formatSpaces(lines, &tokens)
    formatCells(lines, &tokens)
  }

  static func formatIndent(_ lines: [FormatLine], _ tokens: inout TokenSequence) {
    // Count the bracketing delimiters on each line. If a line has a net
    // increase in open brackets, increase the indent level by one and
    // remember how many new openers it had. If the line has a net decrease,
    // compare it to the most recent number of openers and decrease the
    // indent level by one each time it passes a level remembered earlier.
    // The indent stack recognizes degenerate input where brackets are not
    // symmetrical within lines.
    var indents: [Int] = []
    indents.reserveCapacity(10)

    for line in lines {
      guard let first = line.lead.first else { continue }

      if tokens[first].type == .newline {
        // Never place spaces before a newline.
        tokens[first].spacesBefore = 0
        continue
      }

      var netBrackets = 0
      for token in tokens[line.lead] {
        netBrackets += tokenBracketChange(token)
        if token.type == .openHeredoc {
          break
        }
      }
      for token in line.assign.map({ tokens[$0] }) ?? [] {
        netBrackets += tokenBracketChange(token)
      }

      if netBrackets > 0 {
        tokens[first].spacesBefore = 2 * indents.count
        indents.append(netBrackets)
      } else {
        var closed = -netBrackets
        while closed > 0, let last = indents.last {
          if closed > last {
            closed -= last
            indents.removeLast()
          } else if closed < last {
            indents[indents.count - 1] -= closed
            closed = 0
          } else {
            indents.removeLast()
            closed = 0
          }
        }
        tokens[first].spacesBefore = 2 * indents.count
      }
    }
  }

  static func formatSpaces(_ lines: [FormatLine], _ tokens: inout TokenSequence) {
    func formatCell(_ cell: Range<Int>, _ tokens: inout TokenSequence) {
      for i in cell where i < cell.upperBound - 1 {
        let before = i > cell.lowerBound ? tokens[i - 1] : nil
        let space = spaceAfterToken(tokens[i], before: before, after: tokens[i + 1])
        tokens[i + 1].spacesBefore = space ? 1 : 0
      }
    }

    for line in lines {
      formatCell(line.lead, &tokens)
      if let assign = line.assign {
        // The first token of the "assign" cell always has one space before
        // it to separate the equals sign from what it assigns.
        if let first = assign.first {
          tokens[first].spacesBefore = 1
        }
        formatCell(assign, &tokens)
      }
    }
  }

  static func formatCells(_ lines: [FormatLine], _ tokens: inout TokenSequence) {
    // Align a cell over each chain of consecutive lines that have it. The
    // "assign" cell goes first, since moving it also moves the "comment"
    // cell.
    func alignChains(
      _ cell: (FormatLine) -> Range<Int>?, columnsBefore: (FormatLine, TokenSequence) -> Int,
      _ tokens: inout TokenSequence
    ) {
      var chainStart: Int?
      var maxColumns = 0

      func closeChain(_ end: Int, _ tokens: inout TokenSequence) {
        guard let start = chainStart else { return }
        for chainLine in lines[start..<end] {
          if let first = cell(chainLine)?.first {
            tokens[first].spacesBefore = maxColumns - columnsBefore(chainLine, tokens) + 1
          }
        }
        chainStart = nil
        maxColumns = 0
      }

      for (i, line) in lines.enumerated() {
        if cell(line) == nil {
          closeChain(i, &tokens)
        } else {
          chainStart = chainStart ?? i
          maxColumns = max(maxColumns, columnsBefore(line, tokens))
        }
      }
      closeChain(lines.count, &tokens)
    }

    alignChains(
      { $0.assign }, columnsBefore: { line, tokens in columns(of: tokens[line.lead]) }, &tokens)
    alignChains(
      { $0.comment },
      columnsBefore: { line, tokens in
        columns(of: tokens[line.lead]) + (line.assign.map { columns(of: tokens[$0]) } ?? 0)
      }, &tokens)
  }

  /// Reports whether the subject token has a space after it, between the
  /// given tokens. `before` is `nil` if the subject token starts a sequence.
  static func spaceAfterToken(_ subject: Token, before: Token?, after: Token) -> Bool {
    if after.type == .newline {
      return false
    }
    if subject.type == .identifier && after.type == .openParen {
      // Do not split a function name from the open parenthesis of a call.
      return false
    }
    if (subject.type == .identifier && after.type == .doubleColon)
      || (subject.type == .doubleColon && after.type == .identifier)
    {
      // Do not split the namespace segments of a function call.
      return false
    }
    if subject.type == .dot || after.type == .dot {
      return false
    }
    if after.type == .comma || after.type == .ellipsis {
      // No space right before a comma or ... in an argument list.
      return false
    }
    if subject.type == .comma {
      return true
    }
    if subject.type == .quotedLiteral || subject.type == .stringLiteral
      || subject.type == .openQuote
      || subject.type == .openHeredoc || after.type == .quotedLiteral
      || after.type == .stringLiteral
      || after.type == .closeQuote || after.type == .closeHeredoc
    {
      // No extra spaces within templates.
      return false
    }
    if subject.asHCLSyntax().keyword == .in && before?.type == .identifier {
      // In a for expression, the user can use a literal tuple constructor,
      // as in `[for x in [foo]: x]`. Without this case the result is
      // `in[foo]`, as though `in` were a reference.
      return true
    }
    if after.type == .openBracket
      && (subject.type == .identifier || subject.type == .numberLiteral
        || tokenBracketChange(subject) < 0)
    {
      return false
    }
    if subject.type == .bang {
      return false
    }
    if subject.type == .minus {
      // A minus is a subtraction or a negation, and a negation has no space
      // after it. It is a negation if the token before it does not look like
      // the end of an expression.
      switch before?.type {
      case nil:
        // A minus at the start of the input is a negation.
        return false
      case .openParen, .openBrace, .openBracket, .equal, .colon, .comma, .question:
        // A minus right after an open bracket or a separator is a negation.
        return false
      case .plus, .star, .slash, .percent, .minus:
        // A minus right after another arithmetic operator is a negation.
        return false
      case .doubleEqual, .notEqual, .greaterThan, .greaterThanOrEqual, .lessThan, .lessThanOrEqual:
        // A minus right after a comparison operator is a negation.
        return false
      case .and, .or, .bang:
        // A minus right after a logical operator makes no sense, but it is
        // probably a negation.
        return false
      default:
        return true
      }
    }
    if subject.type == .openBrace || after.type == .closeBrace {
      // Unlike other brackets, braces have spaces on both sides, both in
      // single-line nested blocks `foo { bar = baz }` and in object
      // constructors `foo = { bar = baz }`. An open brace followed by a close
      // brace is an exception: `foo {}` and not `foo { }`.
      return !(subject.type == .openBrace && after.type == .closeBrace)
    }
    // If an interpolation is just one object constructor, put a space
    // between `${` and the `{` after it, and between the two braces at the
    // end.
    if (subject.type == .templateInterpolation || subject.type == .templateControl)
      && after.type == .openBrace
    {
      return true
    }
    if subject.type == .closeBrace && after.type == .templateSequenceEnd {
      return true
    }
    if subject.type == .templateSequenceEnd
      && (after.type == .templateInterpolation || after.type == .templateControl)
    {
      // No spaces between interpolated items.
      return false
    }
    if tokenBracketChange(subject) > 0 {
      return false
    }
    if tokenBracketChange(after) < 0 {
      return false
    }
    // Most tokens are separated by spaces.
    return true
  }

  /// Splits the tokens into lines, and the tokens of each line into cells.
  static func linesForFormat(_ tokens: TokenSequence) -> [FormatLine] {
    if tokens.isEmpty {
      return []
    }

    // Count the lines first. With no newlines there is one line.
    var lineCount = 1
    for token in tokens where tokenIsNewline(token) {
      lineCount += 1
    }

    // Put everything in the "lead" cell of each line first.
    var lines = Array(repeating: FormatLine(lead: 0..<0), count: lineCount)
    var lineIndex = 0
    var lineStart = 0
    for (i, token) in tokens.enumerated() {
      if token.type == .endOfFile {
        // The EOF token belongs to no line, and ends the tokens.
        lines[lineIndex].lead = lineStart..<i
        break
      }
      if tokenIsNewline(token) {
        lines[lineIndex].lead = lineStart..<(i + 1)
        lineStart = i + 1
        lineIndex += 1
      }
    }

    // TokenSequence that do not end with an EOF token, such as a fragment from the
    // middle of a file, can leave a line pending here.
    if lineStart < tokens.count {
      var end = tokens.count
      if tokens[end - 1].type == .endOfFile {
        end -= 1
      }
      lines[lineIndex].lead = lineStart..<end
    }

    // Move any trailing comment and attribute assignment into the "comment"
    // and "assign" cells.
    for index in lines.indices {
      var line = lines[index]
      if line.lead.isEmpty {
        // Only the last line can be empty, since all the other lines have a
        // newline token of some kind.
        continue
      }

      if line.lead.count > 1 && tokens[line.lead.upperBound - 1].type == .comment {
        line.comment = (line.lead.upperBound - 1)..<line.lead.upperBound
        line.lead = line.lead.lowerBound..<(line.lead.upperBound - 1)
      }

      if let i = line.lead.dropFirst().first(where: { tokens[$0].type == .equal }) {
        // Move the tokens into "assign" only if the right side seems to be
        // a whole expression. A net positive number of brackets suggests a
        // multi-line expression.
        var netBrackets = 0
        for token in tokens[i..<line.lead.upperBound] {
          netBrackets += tokenBracketChange(token)
        }
        if netBrackets == 0 {
          line.assign = i..<line.lead.upperBound
          line.lead = line.lead.lowerBound..<i
        }
      }
      lines[index] = line
    }

    return lines
  }

  static func tokenIsNewline(_ token: Token) -> Bool {
    switch token.type {
    case .newline:
      return true
    case .comment:
      // Single-line comments (# and //) take their newline, so they are
      // newline tokens too.
      return token.bytes.last == UInt8(ascii: "\n")
    default:
      return false
    }
  }

  static func tokenBracketChange(_ token: Token) -> Int {
    switch token.type {
    case .openBrace, .openBracket, .openParen, .templateControl, .templateInterpolation:
      return 1
    case .closeBrace, .closeBracket, .closeParen, .templateSequenceEnd:
      return -1
    default:
      return 0
    }
  }

  /// One line of source for formatting, with its tokens in up to three
  /// cells:
  ///
  /// - lead: always present, everything up to one of the others
  /// - assign: if the line has an attribute assignment, the tokens from
  ///   the equals sign
  /// - comment: if the line has non-comment tokens and ends with a
  ///   single-line comment, the comment.
  ///
  /// Formatting changes the spaces before the first token of each cell to
  /// align the cells on consecutive lines. Each cell is a range of indices
  /// into the tokens that the lines came from.
  struct FormatLine: Equatable {
    var lead: Range<Int>
    var assign: Range<Int>?
    var comment: Range<Int>?

    init(lead: Range<Int>, assign: Range<Int>? = nil, comment: Range<Int>? = nil) {
      self.lead = lead
      self.assign = assign
      self.comment = comment
    }
  }
}
