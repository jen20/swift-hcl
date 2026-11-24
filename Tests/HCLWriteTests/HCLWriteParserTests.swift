// The trees of TestParse and TestParseExpr are in HCLWriteParserTrees.swift.

import HCL
import Testing

// Internal declarations used: HCLWrite.parse, parseExpr, File.bodyNode,
// partitionTokens, partitionLeadCommentTokens and lexConfiguration, because the
// tests call these internal functions and show the internal tree.
@testable import HCLWrite

private func token(
  _ type: HCLSyntax.TokenType, _ start: Int, _ end: Int
) -> HCLSyntax.Token {
  HCLSyntax.Token(
    type: type, bytes: [],
    range: HCLRange(
      start: HCLPosition(line: 0, column: 0, byte: start),
      end: HCLPosition(line: 0, column: 0, byte: end)))
}

private func byteRange(_ start: Int, _ end: Int) -> HCLRange {
  HCLRange(
    start: HCLPosition(line: 0, column: 0, byte: start),
    end: HCLPosition(line: 0, column: 0, byte: end))
}

private let threeIdents = [
  token(.identifier, 0, 4), token(.identifier, 4, 8), token(.identifier, 8, 12),
]

private let partitionTokensCases:
  [(id: String, tokens: [HCLSyntax.Token], range: HCLRange, start: Int, end: Int)] = [
    ("00", [], byteRange(0, 0), 0, 0),
    ("01", [token(.identifier, 0, 4)], byteRange(0, 4), 0, 1),
    ("02", threeIdents, byteRange(4, 8), 1, 2),
    ("03", threeIdents, byteRange(0, 8), 0, 2),
    ("04", threeIdents, byteRange(4, 12), 1, 3),
  ]

private let partitionLeadCommentTokensCases:
  [(id: String, types: [HCLSyntax.TokenType], start: Int)] = [
    ("00", [], 0),
    ("01", [.comment], 0),
    ("02", [.comment, .comment], 0),
    ("03", [.comment, .newline], 2),
    ("04", [.comment, .newline, .comment], 2),
  ]

private let lexConfigCases: [(input: String, want: [TokenFixture])] = [
  (
    "a  b ",
    [
      tok(.identifier, "a", 0), tok(.identifier, "b", 2),
      tok(.endOfFile, "", 1),
    ]
  ),
  (
    """

    foo "bar" "baz" {
        pizza = " cheese "
    }

    """,
    [
      tok(.newline, "\n", 0),
      tok(.identifier, "foo", 0),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "bar", 0),
      tok(.closeQuote, "\"", 0),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, "baz", 0),
      tok(.closeQuote, "\"", 0),
      tok(.openBrace, "{", 1),
      tok(.newline, "\n", 0),
      tok(.identifier, "pizza", 4),
      tok(.equal, "=", 1),
      tok(.openQuote, "\"", 1),
      tok(.quotedLiteral, " cheese ", 0),
      tok(.closeQuote, "\"", 0),
      tok(.newline, "\n", 0),
      tok(.closeBrace, "}", 0),
      tok(.newline, "\n", 0),
      tok(.endOfFile, "", 0),
    ]
  ),
]

@Suite struct HCLWriteParserTests {
  @Test("TestParse", arguments: parseCases)
  func parse(_ test: TreeCase) throws {
    let (file, diagnostics) = HCLWrite.parse(
      Array(test.input.utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
    ).pair
    #expect(diagnostics.isEmpty, "\(diagnostics)")
    let bodyNode = try #require(file?.bodyNode)
    #expect(dumpTree(bodyNode) == test.want)
  }

  @Test("TestParseExpr", arguments: parseExprCases)
  func parseExpr(_ test: TreeCase) throws {
    let (expression, diagnostics) = HCLWrite.parseExpr(
      Array(test.input.utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
    ).pair
    #expect(diagnostics.isEmpty, "\(diagnostics)")
    let parsed = try #require(expression)
    #expect(dumpTree(parsed) == test.want)
  }

  @Test("TestPartitionTokens", arguments: partitionTokensCases)
  func partitionTokens(
    _ test: (id: String, tokens: [HCLSyntax.Token], range: HCLRange, start: Int, end: Int)
  ) {
    let (start, end) = HCLWrite.partitionTokens(test.tokens[...], test.range)
    #expect(start == test.start)
    #expect(end == test.end)
  }

  @Test("TestPartitionLeadCommentTokens", arguments: partitionLeadCommentTokensCases)
  func partitionLeadCommentTokens(_ test: (id: String, types: [HCLSyntax.TokenType], start: Int)) {
    let tokens = test.types.map { HCLSyntax.Token(type: $0, bytes: [], range: HCLRange.unknown) }
    #expect(HCLWrite.partitionLeadCommentTokens(tokens[...]) == test.start)
  }

  @Test("TestLexConfig", arguments: lexConfigCases)
  func lexConfig(_ test: (input: String, want: [TokenFixture])) {
    #expect(HCLWrite.lexConfiguration(Array(test.input.utf8)) == tokens(test.want))
  }
}
