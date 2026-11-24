import Cty
import HCL

extension HCLWrite.TokenSequence {
  /// The tokens of a constant value.
  ///
  /// A string with two or more lines that ends in a newline, and has only
  /// printable characters, tabs and newlines, becomes a heredoc such as
  /// `<<EOT`. Any other string becomes a quoted string.
  ///
  /// Native syntax has no list, map or set literal. These values become
  /// tuple and object constructors, so a reader needs the type to get the
  /// same value back.
  ///
  /// - Throws: A `CtyPathError` with the path of the first part that source
  ///   code cannot represent: an unknown value, a marked value, a capsule or
  ///   an infinite number.
  public init(literal value: CtyValue) throws(CtyPathError) {
    try HCLTyped.validateLiteral(value)
    self.init(validLiteral: value)
  }

  /// The tokens of a value that `HCLTyped.validateLiteral` accepts.
  init(validLiteral value: CtyValue) {
    self.init()
    HCLWrite.appendTokens(for: value, to: &self)
    HCLWrite.format(&self)
  }

  /// The tokens of a reference to a variable, or to a part of one.
  ///
  /// - Precondition: The traversal is not a pattern, and each index is a
  ///   known string or number.
  public init(_ traversal: HCLTraversal) {
    self.init()
    append(HCLWrite.newIdentifierToken(traversal.rootName))
    for step in traversal.path {
      HCLWrite.appendTokens(for: step, to: &self)
    }
    HCLWrite.format(&self)
  }

  /// The tokens of a traversal that can follow the tokens of another
  /// expression, to traverse into its value.
  ///
  /// - Precondition: The traversal is not a pattern, and each index is a
  ///   known string or number.
  public init(_ traversal: HCLRelativeTraversal) {
    self.init()
    for step in traversal {
      HCLWrite.appendTokens(for: step, to: &self)
    }
    HCLWrite.format(&self)
  }

  /// The token of a name, such as a variable or the key of an object.
  public static func identifier(_ name: String) -> Self {
    [HCLWrite.newIdentifierToken(name)]
  }

  /// The tokens of a tuple constructor with the elements.
  ///
  /// The tokens of each element go into the tuple as they are, without a
  /// check that they are a valid expression.
  public static func tuple(_ elements: [Self]) -> Self {
    var tokens: Self = [.init(type: .openBracket, bytes: [UInt8(ascii: "[")])]
    tokens.append(separatedByCommas: elements)
    tokens.append(.init(type: .closeBracket, bytes: [UInt8(ascii: "]")]))
    HCLWrite.format(&tokens)
    return tokens
  }

  /// The tokens of an object constructor with the attributes, one on each
  /// line.
  ///
  /// The tokens of each name and value go into the object as they are,
  /// without a check that they are a valid expression.
  ///
  /// HCL reads a single identifier in the place of a name as the name
  /// itself. To use the value of a variable as the name, put parentheses
  /// around its tokens.
  public static func object(_ attributes: [(name: Self, value: Self)]) -> Self {
    var tokens: Self = [.init(type: .openBrace, bytes: [UInt8(ascii: "{")])]
    if !attributes.isEmpty {
      tokens.append(HCLWrite.newlineToken())
    }
    for attribute in attributes {
      tokens.append(contentsOf: attribute.name)
      tokens.append(.init(type: .equal, bytes: [UInt8(ascii: "=")]))
      tokens.append(contentsOf: attribute.value)
      tokens.append(HCLWrite.newlineToken())
    }
    tokens.append(.init(type: .closeBrace, bytes: [UInt8(ascii: "}")]))
    HCLWrite.format(&tokens)
    return tokens
  }

  /// The tokens of a call of the function with the arguments.
  ///
  /// The tokens of each argument go into the call as they are, without a
  /// check that they are a valid expression.
  public static func call(_ name: String, _ arguments: Self...) -> Self {
    call(name, arguments: arguments)
  }

  /// The tokens of a call of the function with the arguments.
  ///
  /// The tokens of each argument go into the call as they are, without a
  /// check that they are a valid expression.
  ///
  /// - Parameters:
  ///   - name: The name of the function.
  ///   - arguments: The tokens of each argument.
  ///   - expandsLastArgument: Whether `...` follows the last argument, which
  ///     passes each of its elements as an argument.
  /// - Precondition: `arguments` is not empty if `expandsLastArgument` is
  ///   `true`.
  public static func call(
    _ name: String, arguments: [Self], expandsLastArgument: Bool = false
  ) -> Self {
    var tokens = identifier(name)
    tokens.append(.init(type: .openParen, bytes: [UInt8(ascii: "(")]))
    tokens.append(separatedByCommas: arguments)
    if expandsLastArgument {
      precondition(!arguments.isEmpty, "a call with no arguments has no last argument to expand")
      tokens.append(.init(type: .ellipsis, bytes: Array("...".utf8)))
    }
    tokens.append(.init(type: .closeParen, bytes: [UInt8(ascii: ")")]))
    HCLWrite.format(&tokens)
    return tokens
  }

  private mutating func append(separatedByCommas elements: [Self]) {
    for (index, element) in elements.enumerated() {
      if index > 0 {
        append(.init(type: .comma, bytes: [UInt8(ascii: ",")]))
      }
      append(contentsOf: element)
      HCLWrite.appendNewlineAfterHeredoc(to: &self)
    }
  }
}

extension HCLWrite {
  /// A part of the tokens of a value: a value still to visit, or a token.
  private enum ValueWork {
    case value(CtyValue)
    case token(HCLSyntax.TokenType, [UInt8])
  }

  /// Appends the tokens of the value to `tokens`.
  ///
  /// A stack holds the values and the tokens still to append, the next one
  /// last.
  static func appendTokens(for value: CtyValue, to tokens: inout TokenSequence) {
    var stack: [ValueWork] = [.value(value)]
    while let work = stack.popLast() {
      switch work {
      case .token(let type, let bytes):
        tokens.append(Token(type: type, bytes: bytes))
      case .value(let value):
        appendTokens(forOne: value, to: &tokens, stack: &stack)
      }
    }
  }

  /// Appends the tokens of a primitive value, or pushes the parts of a
  /// collection or structure onto the stack.
  private static func appendTokens(
    forOne value: CtyValue, to tokens: inout TokenSequence, stack: inout [ValueWork]
  ) {
    let type = value.type
    if value.isNull {
      tokens.append(Token(type: .identifier, bytes: Array("null".utf8)))
    } else if type == .bool {
      tokens.append(
        Token(type: .identifier, bytes: Array((value.boolValue ? "true" : "false").utf8)))
    } else if type == .number {
      tokens.append(Token(type: .numberLiteral, bytes: Array(value.decimalString.utf8)))
    } else if type == .string {
      if let lines = heredocLines(value.stringValue) {
        appendHeredoc(lines, to: &tokens)
      } else {
        tokens.append(contentsOf: quotedStringTokens(value.stringValue))
      }
    } else if type.isListType || type.isSetType || type.isTupleType {
      var parts: [ValueWork] = [.token(.openBracket, [UInt8(ascii: "[")])]
      for (index, element) in value.elements.enumerated() {
        if index > 0 {
          parts.append(.token(.comma, [UInt8(ascii: ",")]))
        }
        parts.append(.value(element.value))
        if isHeredoc(element.value) {
          // The closing marker of a heredoc must end its line.
          parts.append(.token(.newline, [UInt8(ascii: "\n")]))
        }
      }
      parts.append(.token(.closeBracket, [UInt8(ascii: "]")]))
      stack.append(contentsOf: parts.reversed())
    } else if type.isMapType || type.isObjectType {
      var parts: [ValueWork] = [.token(.openBrace, [UInt8(ascii: "{")])]
      if value.elementCount > 0 {
        parts.append(.token(.newline, [UInt8(ascii: "\n")]))
      }
      for (key, element) in value.elements {
        let name = key.stringValue
        if canWriteBareObjectKey(name) {
          parts.append(.token(.identifier, Array(name.utf8)))
        } else {
          for token in quotedStringTokens(name) {
            parts.append(.token(token.type, token.bytes))
          }
        }
        parts.append(.token(.equal, [UInt8(ascii: "=")]))
        parts.append(.value(element))
        parts.append(.token(.newline, [UInt8(ascii: "\n")]))
      }
      parts.append(.token(.closeBrace, [UInt8(ascii: "}")]))
      stack.append(contentsOf: parts.reversed())
    } else {
      // A public initializer checks the value first.
      preconditionFailure("a value of type \(type) has no literal")
    }
  }

  /// Appends the tokens of a step of a traversal to `tokens`.
  static func appendTokens(for step: HCLTraversalStep, to tokens: inout TokenSequence) {
    switch step {
    case .attribute(let name, _):
      tokens.append(Token(type: .dot, bytes: [UInt8(ascii: ".")]))
      tokens.append(Token(type: .identifier, bytes: Array(name.utf8)))
    case .index(let key, _):
      tokens.append(Token(type: .openBracket, bytes: [UInt8(ascii: "[")]))
      tokens.append(contentsOf: indexKeyTokens(key))
      tokens.append(Token(type: .closeBracket, bytes: [UInt8(ascii: "]")]))
    case .splat:
      preconditionFailure("a traversal pattern is not an expression")
    }
  }

  /// The tokens of the key of an index step. A string is always quoted,
  /// never a heredoc, because the closing bracket follows it on the line.
  static func indexKeyTokens(_ key: CtyValue) -> TokenSequence {
    precondition(
      key.isKnown && !key.isNull && !key.isMarked && (key.type == .string || key.type == .number),
      "the index of a traversal must be a known string or number")
    return key.type == .string
      ? quotedStringTokens(key.stringValue) : TokenSequence(validLiteral: key)
  }

  /// The tokens of the string as a quoted string, never a heredoc: for a
  /// block label, an object key and a traversal index.
  static func quotedStringTokens(_ string: String) -> TokenSequence {
    var tokens: TokenSequence = [Token(type: .openQuote, bytes: [UInt8(ascii: "\"")])]
    let source = escapeQuotedStringLiteral(string)
    if !source.isEmpty {
      tokens.append(Token(type: .quotedLiteral, bytes: source))
    }
    tokens.append(Token(type: .closeQuote, bytes: [UInt8(ascii: "\"")]))
    return tokens
  }

  /// Whether ``TokenSequence/init(literal:)`` writes the value as a heredoc.
  static func isHeredoc(_ value: CtyValue) -> Bool {
    value.type == .string && value.isKnown && !value.isNull
      && heredocLines(value.stringValue) != nil
  }

  /// The lines of a string that can be a heredoc, each with its newline,
  /// or nil.
  ///
  /// The string must have two or more lines and end in a newline. A
  /// heredoc has no escapes, so the string must have no carriage return
  /// and no other control character except tab.
  static func heredocLines(_ string: String) -> [Substring]? {
    guard string.utf8.last == UInt8(ascii: "\n") else { return nil }
    for scalar in string.unicodeScalars
    where scalar != "\n" && scalar != "\t" && !isPrintable(scalar) {
      return nil
    }
    let lines = string.split(separator: "\n", omittingEmptySubsequences: false).dropLast()
    guard lines.count >= 2 else { return nil }
    return lines.map { string[$0.startIndex..<string.index(after: $0.endIndex)] }
  }

  /// Appends a heredoc with the lines, then its closing marker.
  ///
  /// The marker is `EOT`, or `EOT` and a number if a line is `EOT`. Only
  /// `${` and `%{` need an escape in a heredoc.
  static func appendHeredoc(_ lines: [Substring], to tokens: inout TokenSequence) {
    let escaped = lines.map(escapeTemplateIntroducers)
    // The scanner compares each line, without white space at its ends, to
    // the marker.
    let trimmed = Set(
      escaped.map { line in
        let scalars = String(decoding: line, as: UTF8.self).unicodeScalars
        let start = scalars.firstIndex { !$0.properties.isWhitespace } ?? scalars.endIndex
        let end = scalars.lastIndex { !$0.properties.isWhitespace }.map(scalars.index(after:))
        return String(scalars[start..<max(start, end ?? start)])
      })
    var marker = "EOT"
    var number = 1
    while trimmed.contains(marker) {
      marker = "EOT\(number)"
      number += 1
    }
    tokens.append(Token(type: .openHeredoc, bytes: Array("<<\(marker)\n".utf8)))
    for line in escaped {
      tokens.append(Token(type: .stringLiteral, bytes: line))
    }
    tokens.append(Token(type: .closeHeredoc, bytes: Array(marker.utf8)))
  }

  /// Appends a newline if the tokens end in the closing marker of a
  /// heredoc, which must end its line.
  static func appendNewlineAfterHeredoc(to tokens: inout TokenSequence) {
    if tokens.last?.type == .closeHeredoc {
      tokens.append(Token(type: .newline, bytes: [UInt8(ascii: "\n")]))
    }
  }

  /// The bytes of the text with `${` as `$${` and `%{` as `%%{`.
  static func escapeTemplateIntroducers(_ text: Substring) -> [UInt8] {
    var result: [UInt8] = []
    let scalars = Array(text.unicodeScalars)
    for (index, scalar) in scalars.enumerated() {
      result.append(contentsOf: Array(String(scalar).utf8))
      if scalar == "$" || scalar == "%", index + 1 < scalars.count, scalars[index + 1] == "{" {
        result.append(UInt8(scalar.value))
      }
    }
    return result
  }

  /// A leading bare `for` starts a for expression inside braces. Quote it
  /// in any position so the key also works as the first item.
  static func canWriteBareObjectKey(_ name: String) -> Bool {
    name != "for" && HCLSyntax.isValidIdentifier(name)
  }

  /// The string as the bytes of a quoted string literal, with escapes.
  static func escapeQuotedStringLiteral(_ string: String) -> [UInt8] {
    var result: [UInt8] = []
    let scalars = Array(string.unicodeScalars)
    result.reserveCapacity(scalars.count)
    for (index, scalar) in scalars.enumerated() {
      switch scalar {
      case "\n": result.append(contentsOf: Array(#"\n"#.utf8))
      case "\r": result.append(contentsOf: Array(#"\r"#.utf8))
      case "\t": result.append(contentsOf: Array(#"\t"#.utf8))
      case "\"": result.append(contentsOf: Array(#"\""#.utf8))
      case "\\": result.append(contentsOf: Array(#"\\"#.utf8))
      case "$", "%":
        result.append(UInt8(scalar.value))
        if index + 1 < scalars.count && scalars[index + 1] == "{" {
          // A doubled introducer escapes a template sequence.
          result.append(UInt8(scalar.value))
        }
      default:
        if !isPrintable(scalar) {
          let hex = String(scalar.value, radix: 16)
          let escape =
            scalar.value < 65536
            ? "\\u" + String(repeating: "0", count: max(0, 4 - hex.count)) + hex
            : "\\U" + String(repeating: "0", count: max(0, 8 - hex.count)) + hex
          result.append(contentsOf: Array(escape.utf8))
        } else {
          result.append(contentsOf: Array(String(scalar).utf8))
        }
      }
    }
    return result
  }
}
