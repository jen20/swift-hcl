// The JSON decoder of cty reads tokens and raw values. It allows duplicate
// names and invalid UTF-8. It has no limit on the nesting depth, and it uses
// no recursion.

/// A token of the JSON text.
enum JSONToken: Equatable {
  case null
  case bool(Bool)
  /// The text of a number.
  case number(String)
  case string(String)
  case beginObject
  case endObject
  case beginArray
  case endArray
}

/// The bytes of a JSON text, which the decoders of its parts share.
///
/// A decoder checks the syntax of a value when it reads the value whole. It
/// records the end of each object and array that it checked, so that a
/// decoder of a part of the value skips them in constant time. A decoder of
/// each level of a deeply nested value then does not check the value again.
final class JSONText {
  let bytes: [UInt8]
  /// The end of each object or array that a decoder checked, by its start.
  fileprivate var checkedEnds: [Int: Int] = [:]

  init(_ bytes: [UInt8]) {
    self.bytes = bytes
  }
}

/// An error in the JSON text.
private enum JSONReadError: Error {
  /// The text ends where a top-level value can start.
  case endOfInput
  /// The text ends inside a value.
  case unexpectedEndOfInput
  /// The text is not valid JSON. The string is the message.
  case syntax(String)

  /// The error that the users of the decoder get.
  var ctyError: CtyError {
    switch self {
    case .endOfInput, .unexpectedEndOfInput: CtyError("unexpected end of JSON input")
    case .syntax(let message): CtyError(message)
    }
  }
}

/// A JSON decoder over a range of the bytes of a JSON text.
struct JSONReader {
  private let text: JSONText
  private let bytes: [UInt8]
  private let end: Int
  /// The position after the last token or value read.
  private var position: Int
  /// The state of each open object or array. The first entry is the virtual
  /// array that holds the top-level values.
  private var states: [StateEntry] = [StateEntry(isObject: false, count: 0)]
  /// The start of the next token, or the error before it, if `more()` looked
  /// for it and no read came after that.
  private var peeked: Result<Int, JSONReadError>?
  /// The error that stops the decoder.
  private var failure: JSONReadError?

  private struct StateEntry {
    var isObject: Bool
    var count: Int

    var needObjectName: Bool { isObject && count % 2 == 0 }
    var needObjectValue: Bool { isObject && count % 2 == 1 }

    func needImplicitComma(_ next: TokenStart?) -> Bool {
      !needObjectValue && count > 0 && next != .endObject && next != .endArray
    }
  }

  /// What the first byte of a token tells about it.
  private enum TokenStart {
    case null, `false`, `true`, string, number
    case beginObject, endObject, beginArray, endArray

    /// The token that starts with the byte, or `nil` if no token does.
    init?(_ byte: UInt8) {
      switch Unicode.Scalar(byte) {
      case "n": self = .null
      case "f": self = .false
      case "t": self = .true
      case "\"": self = .string
      case "-", "0"..."9": self = .number
      case "{": self = .beginObject
      case "}": self = .endObject
      case "[": self = .beginArray
      case "]": self = .endArray
      default: return nil
      }
    }
  }

  /// A decoder of the whole text.
  init(_ text: JSONText) {
    self.init(text, range: 0..<text.bytes.count)
  }

  /// A decoder of a range of the text.
  init(_ text: JSONText, range: Range<Int>) {
    self.text = text
    self.bytes = text.bytes
    self.end = range.upperBound
    self.position = range.lowerBound
  }

  // MARK: Reading

  /// The next token.
  mutating func token() throws(CtyError) -> JSONToken {
    if let failure { throw failure.ctyError }
    do {
      return try readToken()
    } catch {
      throw error.ctyError
    }
  }

  /// Whether another element or attribute follows in the current object or
  /// array.
  mutating func more() -> Bool {
    let next = peeked ?? Result { () throws(JSONReadError) in try startOfNext() }
    peeked = next
    switch next {
    case .success(let index):
      let start = TokenStart(bytes[index])
      return start != .endObject && start != .endArray
    case .failure(let error):
      failure = failure ?? error
      if case .endOfInput = failure { return false }
      return true
    }
  }

  /// Reads the next value whole and returns its range in the text.
  mutating func readRawValue() throws(CtyError) -> Range<Int> {
    if let failure { throw failure.ctyError }
    do {
      return try readValue()
    } catch {
      failure = error
      throw error.ctyError
    }
  }

  // MARK: Syntax

  private var last: StateEntry {
    get { states[states.count - 1] }
    set { states[states.count - 1] = newValue }
  }

  /// The delimiter that must come before the next token, if any.
  private func delimiter(before next: TokenStart?) -> Unicode.Scalar? {
    if last.needObjectValue { return ":" }
    if last.needImplicitComma(next) && states.count > 1 { return "," }
    return nil
  }

  private func skipWhitespace(_ start: Int) -> Int {
    var index = start
    while index < end {
      switch bytes[index] {
      case 0x20, 0x0D, 0x0A, 0x09: index += 1
      default: return index
      }
    }
    return index
  }

  /// Finds the start of the next token, after whitespace and the delimiter
  /// that must come before it.
  private func startOfNext() throws(JSONReadError) -> Int {
    var index = skipWhitespace(position)
    if index == end {
      throw states.count == 1 ? .endOfInput : .unexpectedEndOfInput
    }
    var found: Unicode.Scalar?
    if bytes[index] == UInt8(ascii: ":") || bytes[index] == UInt8(ascii: ",") {
      found = Unicode.Scalar(bytes[index])
      index = skipWhitespace(index + 1)
      if index == end {
        guard delimiter(before: .string) == found else {
          throw delimiterError(before: .string)
        }
        throw .unexpectedEndOfInput
      }
    }
    let next = TokenStart(bytes[index])
    guard delimiter(before: next) == found else { throw delimiterError(before: next) }
    return index
  }

  /// The error for a delimiter that is missing, or not the right one.
  private func delimiterError(before next: TokenStart?) -> JSONReadError {
    let place =
      switch delimiter(before: next) {
      case ":": "after object key"
      case ",": last.isObject ? "after object key:value pair" : "after array element"
      default: "looking for beginning of value"
      }
    return .syntax("invalid character \(quoteCharacter(at: skipWhitespace(position))) \(place)")
  }

  /// The start of the next token: the peeked one, or a new one.
  private mutating func takeNext() throws(JSONReadError) -> Int {
    defer { peeked = nil }
    if let peeked { return try peeked.get() }
    return try startOfNext()
  }

  private mutating func readToken() throws(JSONReadError) -> JSONToken {
    let start = try takeNext()
    switch TokenStart(bytes[start]) {
    case .null: return try readLiteral("null", at: start, as: .null)
    case .false: return try readLiteral("false", at: start, as: .bool(false))
    case .true: return try readLiteral("true", at: start, as: .bool(true))
    case .string:
      let after = try consumeString(start)
      last.count += 1
      position = after
      return .string(unquote(start..<after))
    case .number:
      let after = try consumeNumber(start)
      try appendLiteral()
      position = after
      return .number(String(decoding: bytes[start..<after], as: UTF8.self))
    case .beginObject: return try begin(.beginObject, isObject: true, at: start)
    case .beginArray: return try begin(.beginArray, isObject: false, at: start)
    case .endObject:
      guard last.isObject else { throw mismatchError(at: start) }
      if last.needObjectValue { throw .syntax("missing value after object key") }
      states.removeLast()
      position = start + 1
      return .endObject
    case .endArray:
      guard !last.isObject, states.count > 1 else { throw mismatchError(at: start) }
      states.removeLast()
      position = start + 1
      return .endArray
    case nil:
      throw .syntax(
        "invalid character \(quoteCharacter(at: start)) looking for beginning of value")
    }
  }

  private mutating func readLiteral(_ text: String, at start: Int, as token: JSONToken)
    throws(JSONReadError) -> JSONToken
  {
    let after = try consumeLiteral(start, text)
    try appendLiteral()
    position = after
    return token
  }

  private mutating func begin(_ token: JSONToken, isObject: Bool, at start: Int)
    throws(JSONReadError) -> JSONToken
  {
    try appendLiteral()
    states.append(StateEntry(isObject: isObject, count: 0))
    position = start + 1
    return token
  }

  private mutating func appendLiteral() throws(JSONReadError) {
    if last.needObjectName { throw .syntax("object member name must be a string") }
    last.count += 1
  }

  private func mismatchError(at index: Int) -> JSONReadError {
    var place = "looking for beginning of value"
    if states.count > 1 && last.count > 0 {
      place = last.isObject ? "after object key:value pair" : "after array element"
    }
    return .syntax("invalid character \(quoteCharacter(at: index)) \(place)")
  }

  private mutating func readValue() throws(JSONReadError) -> Range<Int> {
    let start = try takeNext()
    let after = try consumeValue(start)
    if TokenStart(bytes[start]) == .string {
      last.count += 1
    } else {
      try appendLiteral()
    }
    position = after
    return start..<after
  }

  /// Checks the syntax of one value and returns the position after it.
  /// It uses a stack, not recursion.
  private func consumeValue(_ start: Int) throws(JSONReadError) -> Int {
    // Each open object or array: its start, and whether it is an object.
    var open: [(start: Int, isObject: Bool)] = []
    var index = start
    // The loop reads one value at index, then the text after it in the
    // innermost open container.
    while true {
      if index == end { throw .unexpectedEndOfInput }
      let next = TokenStart(bytes[index])
      switch next {
      case .null: index = try consumeLiteral(index, "null")
      case .false: index = try consumeLiteral(index, "false")
      case .true: index = try consumeLiteral(index, "true")
      case .string: index = try consumeString(index)
      case .number: index = try consumeNumber(index)
      case .beginObject, .beginArray:
        if let checkedEnd = text.checkedEnds[index] {
          index = checkedEnd
          break
        }
        let isObject = next == .beginObject
        let containerStart = index
        index = skipWhitespace(index + 1)
        if index == end { throw .unexpectedEndOfInput }
        if bytes[index] == (isObject ? UInt8(ascii: "}") : UInt8(ascii: "]")) {
          index += 1
          text.checkedEnds[containerStart] = index
          break
        }
        open.append((containerStart, isObject))
        if isObject {
          index = try consumeObjectName(index)
        }
        continue
      case .endObject, .endArray, nil:
        if next == (last.isObject ? .endArray : .endObject) {
          throw mismatchError(at: index)
        }
        throw .syntax(
          "invalid character \(quoteCharacter(at: index)) looking for beginning of value")
      }
      // After a value: close the containers that end here.
      while let container = open.last {
        index = skipWhitespace(index)
        if index == end { throw .unexpectedEndOfInput }
        let byte = bytes[index]
        if byte == UInt8(ascii: ",") {
          index = skipWhitespace(index + 1)
          if container.isObject {
            index = try consumeObjectName(index)
          }
          break
        }
        if byte == (container.isObject ? UInt8(ascii: "}") : UInt8(ascii: "]")) {
          index += 1
          text.checkedEnds[container.start] = index
          open.removeLast()
          continue
        }
        let place = container.isObject ? "after object key:value pair" : "after array element"
        throw .syntax("invalid character \(quoteCharacter(at: index)) \(place)")
      }
      if open.isEmpty { return index }
      index = skipWhitespace(index)
    }
  }

  /// Checks the name of an attribute and the colon after it, and returns
  /// the position of its value.
  private func consumeObjectName(_ start: Int) throws(JSONReadError) -> Int {
    var index = skipWhitespace(start)
    if index == end { throw .unexpectedEndOfInput }
    guard bytes[index] == UInt8(ascii: "\"") else {
      throw .syntax(
        "invalid character \(quoteCharacter(at: index)) looking for beginning of object key string"
      )
    }
    index = skipWhitespace(try consumeString(index))
    if index == end { throw .unexpectedEndOfInput }
    guard bytes[index] == UInt8(ascii: ":") else {
      throw .syntax("invalid character \(quoteCharacter(at: index)) after object key")
    }
    index = skipWhitespace(index + 1)
    if index == end { throw .unexpectedEndOfInput }
    return index
  }

  // MARK: Tokens

  private func consumeLiteral(_ start: Int, _ literal: String) throws(JSONReadError) -> Int {
    var index = start
    for expected in literal.utf8 {
      if index == end { throw .unexpectedEndOfInput }
      if bytes[index] != expected {
        let want = quoteScalar(Unicode.Scalar(expected))
        throw .syntax(
          "invalid character \(quoteCharacter(at: index)) in literal \(literal) (expecting \(want))"
        )
      }
      index += 1
    }
    return index
  }

  private func consumeNumber(_ start: Int) throws(JSONReadError) -> Int {
    do {
      return try JSONWire.consumeNumber(bytes, from: start, to: end)
    } catch {
      throw readError(error)
    }
  }

  private func consumeString(_ start: Int) throws(JSONReadError) -> Int {
    do {
      return try JSONWire.consumeString(bytes, from: start, to: end)
    } catch {
      throw readError(error)
    }
  }

  /// The read error for an error in a token.
  private func readError(_ error: JSONWire.Error) -> JSONReadError {
    switch error {
    case .unexpectedEOF:
      return .unexpectedEndOfInput
    case .invalidEscape(let range):
      let what = String(decoding: bytes[range], as: UTF8.self)
      return .syntax("invalid escape sequence \(invalidText(what)) in string")
    case .invalidCharacter(let index, let place):
      return .syntax("invalid character \(quoteCharacter(at: index)) \(place)")
    }
  }

  private func unquote(_ range: Range<Int>) -> String {
    JSONWire.unquote(bytes, in: range)
  }

  /// The character at the index, in quotes for an error message.
  private func quoteCharacter(at index: Int) -> String {
    let (scalar, _) = decodeScalar(bytes, at: index, end: end)
    guard let scalar else {
      guard index < end else { return "''" }
      return "'\\x" + String(bytes[index], radix: 16) + "'"
    }
    return quoteScalar(scalar)
  }
}

/// The text in an error message about invalid text: in backquotes, or as a
/// quoted string if it has a backquote, a space or a character that is not
/// printable.
private func invalidText(_ text: String) -> String {
  let needEscape = text.unicodeScalars.contains {
    $0 == "`" || $0 == "\u{FFFD}" || $0.properties.isWhitespace || !isPrintable($0)
  }
  if text.unicodeScalars.count == 1 { return quoteScalar(text.unicodeScalars.first!) }
  return needEscape ? quoteString(text) : "`" + text + "`"
}

/// The scalar that starts at the index, and the number of its bytes. For
/// invalid UTF-8 the scalar is `nil` and the number is 1, so that each invalid
/// byte becomes one replacement character.
package func decodeScalar(_ bytes: [UInt8], at index: Int, end: Int) -> (Unicode.Scalar?, Int) {
  var iterator = bytes[index..<end].makeIterator()
  var parser = Unicode.UTF8.ForwardParser()
  switch parser.parseScalar(from: &iterator) {
  case .valid(let encoded): return (Unicode.UTF8.decode(encoded), encoded.count)
  case .error: return (nil, 1)
  case .emptyInput: return (nil, 0)
  }
}

/// Whether the bytes from the index to the end are the start of a character
/// in UTF-8 that has more bytes.
func isTruncatedScalar(_ bytes: [UInt8], at index: Int, end: Int) -> Bool {
  let width =
    switch bytes[index] {
    case 0xC2...0xDF: 2
    case 0xE0...0xEF: 3
    case 0xF0...0xF4: 4
    default: 1
    }
  guard end - index < width else { return false }
  var iterator = bytes[index..<end].makeIterator()
  var parser = Unicode.UTF8.ForwardParser()
  // An error in the bytes that are there has a smaller length.
  guard case .error(let length) = parser.parseScalar(from: &iterator) else { return false }
  return length == end - index
}
