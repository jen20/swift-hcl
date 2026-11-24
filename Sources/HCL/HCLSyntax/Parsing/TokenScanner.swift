import Cty

extension HCLSyntax {
  /// The kind of source that the scanner reads.
  enum ScanMode: Sendable {
    /// A file or an expression.
    case normal
    /// A bare template.
    case template
    /// Identifiers only.
    case identifierOnly
  }

  /// Splits native syntax source into tokens. The result always ends with
  /// an end-of-file token. A UTF-8 byte order mark at the start is skipped,
  /// but its bytes count in the ranges.
  static func scanTokens(
    _ source: [UInt8], filename: String, start: HCLPosition, mode: ScanMode
  ) -> [Token] {
    var scanner = TokenScanner(source, filename: filename, start: start, mode: mode)
    scanner.scan()
    return scanner.tokens
  }
}

/// A cursor that reads source and collects tokens.
///
/// Quoted strings, heredocs and the expressions in them nest to any depth.
/// The scanner keeps the modes that are open in an array, not on the call
/// stack.
private struct TokenScanner {
  /// What the source at the cursor is part of.
  enum Mode {
    /// Attributes, blocks and expressions. `openBraces` counts the braces
    /// that are open. If `isInTemplate` is true, the brace that closes none
    /// of them ends the sequence, such as `${…}`, and this mode.
    case expression(isInTemplate: Bool, openBraces: Int)
    /// The text of a quoted template, up to its closing quote.
    case quotedTemplate
    /// The text of a heredoc, up to a line with only the marker.
    case heredoc(marker: ArraySlice<UInt8>, isAtLineStart: Bool)
    /// The text of a bare template, up to the end of the input.
    case bareTemplate
    /// Identifiers only.
    case identifiers
  }

  let bytes: [UInt8]
  let filename: String
  /// The byte of the source position of the first byte of the input.
  let firstByte: Int

  /// The index of the next byte to read.
  var index: Int
  /// The source position after the last token.
  var position: HCLPosition
  /// The modes that are open, with the current one last. The first one
  /// never closes.
  var modes: [Mode]
  var tokens: [HCLSyntax.Token] = []

  init(_ source: [UInt8], filename: String, start: HCLPosition, mode: HCLSyntax.ScanMode) {
    bytes = source
    self.filename = filename
    firstByte = start.byte
    index = HCLSyntax.utf8BOMLength(source)
    position = start.advanced(bytes: index, columns: 0)
    modes =
      switch mode {
      case .normal: [.expression(isInTemplate: false, openBraces: 0)]
      case .template: [.bareTemplate]
      case .identifierOnly: [.identifiers]
      }
  }

  mutating func scan() {
    while index < bytes.endIndex {
      switch modes[modes.count - 1] {
      case .expression(let isInTemplate, let openBraces):
        scanExpression(isInTemplate: isInTemplate, openBraces: openBraces)
      case .quotedTemplate:
        scanQuotedTemplate()
      case .heredoc(let marker, let isAtLineStart):
        scanHeredoc(marker: marker, isAtLineStart: isAtLineStart)
      case .bareTemplate:
        scanBareTemplate()
      case .identifiers:
        emit(.identifier, upTo: identifierEnd(at: index)) ?? scanUnknownCharacter()
      }
    }
    // This token gives the parser a position for the error about source
    // that ends too early.
    emit(.endOfFile, upTo: index)
  }

  // MARK: Modes

  mutating func scanExpression(isInTemplate: Bool, openBraces: Int) {
    guard let first = character(at: index) else { return }
    let second = character(at: index + 1)
    switch first {
    case " ", "\t":
      index += 1
      while let next = character(at: index), next == " " || next == "\t" { index += 1 }
    case "0"..."9":
      emit(.numberLiteral, upTo: numberEnd(at: index))
    case "\"":
      emit(.openQuote, length: 1)
      modes.append(.quotedTemplate)
    case "{":
      emit(.openBrace, length: 1)
      setOpenBraces(openBraces + 1)
    case "}" where isInTemplate && openBraces == 0:
      emit(.templateSequenceEnd, length: 1)
      modes.removeLast()
    case "}":
      emit(.closeBrace, length: 1)
      setOpenBraces(openBraces - 1)
    case "~" where second == "}":
      // This is always the end of a sequence, so that the parser can report
      // one that closes a plain brace.
      emit(.templateSequenceEnd, length: 2)
      if isInTemplate && openBraces == 0 {
        modes.removeLast()
      } else {
        setOpenBraces(openBraces - 1)
      }
    case "#", "/":
      emit(.comment, upTo: commentEnd(at: index)) ?? emit(.slash, length: 1)
    case "\n", "\r":
      emit(.newline, upTo: newlineEnd(at: index)) ?? scanUnknownCharacter()
    case "<" where second == "<":
      guard let end = heredocIntroducerEnd(at: index) else { return emit(.lessThan, length: 1) }
      let marker = heredocMarker(index..<end)
      emit(.openHeredoc, upTo: end)
      modes.append(.heredoc(marker: marker, isAtLineStart: true))
    case "." where second == "." && character(at: index + 2) == ".":
      emit(.ellipsis, length: 3)
    default:
      if let second, let type = Self.operatorType(first, second) {
        emit(type, length: 2)
      } else if let type = Self.operatorType(first) {
        emit(type, length: 1)
      } else {
        emit(.identifier, upTo: identifierEnd(at: index)) ?? scanUnknownCharacter()
      }
    }
  }

  mutating func setOpenBraces(_ count: Int) {
    guard case .expression(let isInTemplate, _) = modes[modes.count - 1] else { return }
    modes[modes.count - 1] = .expression(isInTemplate: isInTemplate, openBraces: count)
  }

  mutating func scanQuotedTemplate() {
    if scanSequenceStart() { return }
    switch character(at: index) {
    case "\"":
      emit(.closeQuote, length: 1)
      modes.removeLast()
    case "$", "%":
      if let end = sequenceEscapeEnd(at: index) {
        emit(.quotedLiteral, upTo: end)
      } else if index + 1 < bytes.endIndex {
        emit(.quotedLiteral, length: 1)
      } else {
        emit(.invalid, length: 1)
      }
    case "\n", "\r":
      var end = index + 1
      while let next = character(at: end), next == "\n" || next == "\r" { end += 1 }
      emit(.quotedNewline, upTo: end)
    default:
      emit(.quotedLiteral, upTo: quotedTextEnd(at: index)) ?? scanUnknownCharacter()
    }
  }

  mutating func scanHeredoc(marker: ArraySlice<UInt8>, isAtLineStart: Bool) {
    if scanSequenceStart() { return }
    guard let text = templateText(at: index) else { return scanUnknownTemplateText() }
    if isAtLineStart && text.endsLine
      && bytes[index..<text.end].trimmingWhitespace().elementsEqual(marker)
    {
      // The newline is a token of its own, because it also ends the
      // attribute definition.
      let newline = bytes[text.end - 2] == UInt8(ascii: "\r") ? text.end - 2 : text.end - 1
      emit(.closeHeredoc, upTo: newline)
      emit(.newline, upTo: text.end)
      modes.removeLast()
    } else {
      emit(.stringLiteral, upTo: text.end)
      modes[modes.count - 1] = .heredoc(marker: marker, isAtLineStart: text.endsLine)
    }
  }

  mutating func scanBareTemplate() {
    if scanSequenceStart() { return }
    guard let text = templateText(at: index) else { return scanUnknownTemplateText() }
    emit(.stringLiteral, upTo: text.end)
  }

  /// Reads the start of an interpolation or a directive in any template, if
  /// there is one.
  mutating func scanSequenceStart() -> Bool {
    guard let end = sequenceStartEnd(at: index) else { return false }
    emit(
      character(at: index) == "$" ? .templateInterpolation : .templateControl, upTo: end)
    if case .heredoc(let marker, _) = modes[modes.count - 1] {
      modes[modes.count - 1] = .heredoc(marker: marker, isAtLineStart: false)
    }
    modes.append(.expression(isInTemplate: true, openBraces: 0))
    return true
  }

  /// Reads a character that has no meaning in the current mode, or one byte
  /// if it is not UTF-8.
  mutating func scanUnknownCharacter() {
    emit(.invalid, upTo: characterEnd(at: index)) ?? emit(.badUTF8, length: 1)
  }

  /// Reads a byte in a heredoc or a bare template that does not start text.
  mutating func scanUnknownTemplateText() {
    if bytes[index] >= 0x80 {
      emit(.badUTF8, length: 1)
    } else if modes.count == 1 {
      // A bare template can end with a "$" or a "%" alone.
      emit(.stringLiteral, upTo: bytes.endIndex)
    } else {
      emit(.invalid, upTo: bytes.endIndex)
    }
  }

  // MARK: Tokens

  mutating func emit(_ type: HCLSyntax.TokenType, length: Int) {
    emit(type, upTo: index + length)
  }

  /// Adds a token if there is an end for it. Otherwise it gives `nil`, so
  /// that the caller can try something else.
  mutating func emit(_ type: HCLSyntax.TokenType, upTo end: Int?) -> Void? {
    end.map { emit(type, upTo: $0) }
  }

  /// Adds a token of the bytes from the cursor to `end`, and moves the
  /// cursor there.
  mutating func emit(_ type: HCLSyntax.TokenType, upTo end: Int) {
    // Only spaces and tabs can be between tokens, so bytes are columns.
    let gap = index + firstByte - position.byte
    let start = position.advanced(bytes: gap, columns: gap)

    let text = bytes[index..<end]
    position = start
    for length in UnicodeUtil.graphemeClusterLengths(text) {
      let isNewline = newlineEnd(at: index) == index + length
      position =
        isNewline
        ? position.nextLine(bytes: length) : position.advanced(bytes: length, columns: 1)
      index += length
    }
    tokens.append(
      HCLSyntax.Token(
        type: type, bytes: text,
        range: HCLRange(filename: filename, start: start, end: position)))
  }

  static func operatorType(
    _ first: Unicode.Scalar, _ second: Unicode.Scalar
  ) -> HCLSyntax.TokenType? {
    switch (first, second) {
    case ("=", "="): .doubleEqual
    case ("=", ">"): .fatArrow
    case ("!", "="): .notEqual
    case (">", "="): .greaterThanOrEqual
    case ("<", "="): .lessThanOrEqual
    case ("&", "&"): .and
    case ("|", "|"): .or
    case (":", ":"): .doubleColon
    default: nil
    }
  }

  static func operatorType(_ character: Unicode.Scalar) -> HCLSyntax.TokenType? {
    switch character {
    case "[": .openBracket
    case "]": .closeBracket
    case "(": .openParen
    case ")": .closeParen
    case ".": .dot
    case ",": .comma
    case "*": .star
    case "%": .percent
    case "+": .plus
    case "-": .minus
    case "=": .equal
    case "<": .lessThan
    case ">": .greaterThan
    case "!": .bang
    case "?": .question
    case ":": .colon
    case "&": .bitwiseAnd
    case "|": .bitwiseOr
    case "~": .bitwiseNot
    case "^": .bitwiseXor
    case ";": .semicolon
    case "`": .backtick
    case "'": .apostrophe
    default: nil
    }
  }

  // MARK: Lookahead
  //
  // Each function gives the index after a construct that starts at an
  // index, or nil if the construct does not start there.

  /// The byte at the index as a character, or `nil` at the end. A byte of a
  /// character that is not ASCII never equals an ASCII character.
  func character(at index: Int) -> Unicode.Scalar? {
    index < bytes.endIndex ? Unicode.Scalar(bytes[index]) : nil
  }

  /// The end of one character of any kind. It does not find every sequence
  /// that UTF-8 forbids: an overlong one is also a character here.
  func characterEnd(at index: Int) -> Int? {
    guard index < bytes.endIndex else { return nil }
    let length: Int
    switch bytes[index] {
    case 0x00...0x7F: return index + 1
    case 0xC0...0xDF: length = 2
    case 0xE0...0xEF: length = 3
    case 0xF0...0xF7: length = 4
    default: return nil
    }
    let continuations = bytes[(index + 1)...].prefix(length - 1)
    guard continuations.count == length - 1,
      continuations.allSatisfy({ (0x80...0xBF).contains($0) })
    else { return nil }
    return index + length
  }

  /// The end of a character that has the property.
  func characterEnd(
    at index: Int, where hasProperty: (Unicode.Scalar.Properties) -> Bool
  ) -> Int? {
    var iterator = bytes[index...].prefix(4).makeIterator()
    var parser = Unicode.UTF8.ForwardParser()
    guard case .valid(let encoded) = parser.parseScalar(from: &iterator),
      hasProperty(Unicode.UTF8.decode(encoded).properties)
    else { return nil }
    return index + encoded.count
  }

  func newlineEnd(at index: Int) -> Int? {
    switch character(at: index) {
    case "\n": index + 1
    case "\r": character(at: index + 1) == "\n" ? index + 2 : nil
    default: nil
    }
  }

  func identifierEnd(at index: Int) -> Int? {
    guard
      var end = character(at: index) == "_"
        ? index + 1 : characterEnd(at: index, where: \.isIDStart)
    else { return nil }
    while end < bytes.endIndex,
      let next = character(at: end) == "-"
        ? end + 1 : characterEnd(at: end, where: \.isIDContinue)
    {
      end = next
    }
    return end
  }

  /// The end of a number that starts with the digit at the index. Points
  /// are part of the number only if a digit comes after them.
  func numberEnd(at index: Int) -> Int {
    var end = index + 1
    var next = end
    while let character = character(at: next) {
      switch character {
      case "0"..."9":
        next += 1
        end = next
      case ".":
        next += 1
      case "e", "E":
        next += 1
        if let sign = self.character(at: next), sign == "+" || sign == "-" { next += 1 }
        guard next < bytes.endIndex, bytes[next].isASCIIDigit else { return end }
      default:
        return end
      }
    }
    return end
  }

  func commentEnd(at index: Int) -> Int? {
    let second = character(at: index + 1)
    if character(at: index) == "#" || second == "/" {
      // A line comment has its newline in it.
      let newline = bytes[(index + 1)...].firstIndex(of: UInt8(ascii: "\n"))
      return newline.map { $0 + 1 } ?? bytes.endIndex
    }
    guard second == "*" else { return nil }
    var end = index + 2
    while end + 1 < bytes.endIndex {
      if character(at: end) == "*" && character(at: end + 1) == "/" { return end + 2 }
      end += 1
    }
    return nil
  }

  /// The end of a heredoc introducer, such as `<<EOT` or `<<-EOT`, and its
  /// newline.
  func heredocIntroducerEnd(at index: Int) -> Int? {
    let name = character(at: index + 2) == "-" ? index + 3 : index + 2
    guard name < bytes.endIndex else { return nil }
    return identifierEnd(at: name).flatMap { newlineEnd(at: $0) }
  }

  /// The marker in a heredoc introducer.
  func heredocMarker(_ introducer: Range<Int>) -> ArraySlice<UInt8> {
    let name = bytes[introducer].dropFirst(2).trimmingWhitespace()
    return name.first == UInt8(ascii: "-") ? name.dropFirst() : name
  }

  /// The end of `${`, `${~`, `%{` or `%{~`.
  func sequenceStartEnd(at index: Int) -> Int? {
    guard let first = character(at: index), first == "$" || first == "%",
      character(at: index + 1) == "{"
    else { return nil }
    return character(at: index + 2) == "~" ? index + 3 : index + 2
  }

  /// The end of `$${` or `%%{`, which stand for the text `${` and `%{`.
  func sequenceEscapeEnd(at index: Int) -> Int? {
    guard character(at: index) == character(at: index + 1) else { return nil }
    return sequenceStartEnd(at: index + 1)
  }

  /// The end of the text in a quoted template that is literal, with its
  /// escape sequences.
  func quotedTextEnd(at index: Int) -> Int? {
    var end = index
    scan: while let character = character(at: end) {
      switch character {
      case "$", "%", "\"", "\n", "\r":
        break scan
      case "\\":
        guard let escaped = self.character(at: end + 1), escaped != "\n", escaped != "\r",
          let next = characterEnd(at: end + 1)
        else { break scan }
        end = next
      default:
        guard let next = characterEnd(at: end) else { break scan }
        end = next
      }
    }
    return end > index ? end : nil
  }

  /// The end of the text in a heredoc or a bare template that is literal.
  /// It is at most one line, with its newline.
  func templateText(at index: Int) -> (end: Int, endsLine: Bool)? {
    var end = index
    if let first = character(at: index), first == "$" || first == "%" {
      if let escape = sequenceEscapeEnd(at: index) {
        end = escape
      } else {
        // A "$" that starts nothing is a token of its own. If the newline
        // comes after the next byte, that byte is also in the token. The
        // value of the template does not depend on this, but the tokens are
        // the same as those of Go.
        guard index + 1 < bytes.endIndex else { return nil }
        switch character(at: index + 2) {
        case "\n": return (index + 2, true)
        case "\r": return (index + 2, false)
        default: return (index + 1, false)
        }
      }
    } else {
      while let character = character(at: end), !["$", "%", "\n", "\r"].contains(character),
        let next = characterEnd(at: end)
      {
        end = next
      }
    }
    if let newline = newlineEnd(at: end) { return (newline, true) }
    return end > index ? (end, false) : nil
  }
}

extension ArraySlice<UInt8> {
  /// The UTF-8 text without the white space at its start and its end.
  fileprivate func trimmingWhitespace() -> ArraySlice<UInt8> {
    var text = self
    while true {
      var iterator = text.makeIterator()
      var parser = Unicode.UTF8.ForwardParser()
      guard case .valid(let encoded) = parser.parseScalar(from: &iterator),
        Unicode.UTF8.decode(encoded).properties.isWhitespace
      else { break }
      text = text.dropFirst(encoded.count)
    }
    while true {
      var iterator = text.reversed().makeIterator()
      var parser = Unicode.UTF8.ReverseParser()
      guard case .valid(let encoded) = parser.parseScalar(from: &iterator),
        Unicode.UTF8.decode(encoded).properties.isWhitespace
      else { break }
      text = text.dropLast(encoded.count)
    }
    return text
  }
}
