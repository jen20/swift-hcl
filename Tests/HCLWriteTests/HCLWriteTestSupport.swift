// Helpers for the hclwrite tests.

import HCL
import HCLWrite
import Testing

/// A case of a test that compares a parsed tree with an expected tree.
/// The tree is the text that `dumpTree` gives.
struct TreeCase: Sendable, CustomTestStringConvertible {
  var id: String
  var input: String
  var want: String

  init(_ id: String, _ input: String, _ want: String) {
    self.id = id
    self.input = input
    self.want = want
  }

  var testDescription: String { id }
}

/// The source of the tokens as a string.
func text(_ tokens: HCLWrite.TokenSequence) -> String {
  String(decoding: tokens.bytes, as: UTF8.self)
}

/// Parses the source, which must have no diagnostics.
func mustParseConfig(
  _ source: String, sourceLocation: SourceLocation = #_sourceLocation
) throws -> HCLWrite.File {
  let (file, diagnostics) = HCLWrite.parseConfiguration(Array(source.utf8), filename: "").pair
  #expect(diagnostics.isEmpty, "\(diagnostics)", sourceLocation: sourceLocation)
  return try #require(file, sourceLocation: sourceLocation)
}

/// Token data shared by parameterized tests. Each test builds its own
/// mutable writer tokens.
struct TokenFixture: Sendable {
  let type: HCLSyntax.TokenType
  let text: String
  let spacesBefore: Int

  var token: HCLWrite.Token {
    HCLWrite.Token(type: type, bytes: Array(text.utf8), spacesBefore: spacesBefore)
  }
}

func tok(_ type: HCLSyntax.TokenType, _ text: String, _ spacesBefore: Int) -> TokenFixture {
  TokenFixture(type: type, text: text, spacesBefore: spacesBefore)
}

func tokens(_ fixtures: [TokenFixture]) -> HCLWrite.TokenSequence {
  HCLWrite.TokenSequence(fixtures.map(\.token))
}

extension HCLWrite.Expression {
  /// The object constructor that the expression is, if it is one.
  var objectConstructor: HCLWrite.ObjectConstructorExpression? {
    if case .object(let object) = kind { object } else { nil }
  }

  /// The function call that the expression is, if it is one.
  var functionCall: HCLWrite.FunctionCallExpression? {
    if case .functionCall(let call) = kind { call } else { nil }
  }
}

func describe(_ fixtures: [TokenFixture]) -> String {
  describe(tokens(fixtures))
}

/// The tokens as text, one token a line: the type, the bytes and the
/// spaces before. Two lists of tokens are equal if their texts are equal,
/// and a failed comparison of the texts is easy to read.
func describe(_ tokens: HCLWrite.TokenSequence) -> String {
  tokens.map { token in
    let bytes = String(decoding: token.bytes, as: UTF8.self)
    return "\(token.type) \(bytes.debugDescription) \(token.spacesBefore)"
  }.joined(separator: "\n")
}

/// The string without spaces, tabs and newlines at its ends.
func trimSpace(_ string: String) -> String {
  let isSpace: (Character) -> Bool = { $0.isWhitespace }
  guard let start = string.firstIndex(where: { !isSpace($0) }) else { return "" }
  let end = string.lastIndex(where: { !isSpace($0) })!
  return String(string[start...end])
}

extension HCLEncodingError {
  /// The name of the case of the reason.
  var reasonName: String {
    switch reason {
    case .duplicateName: "duplicateName"
    case .invalidAttributeName: "invalidAttributeName"
    case .invalidBlockTypeName: "invalidBlockTypeName"
    case .invalidValue: "invalidValue"
    }
  }
}
