import Testing

// Internal declarations used: HCLSyntax.scanTokens, HCLSyntax.checkInvalidTokens,
// HCLSyntax.tokenOpensFlushHeredoc and Token.keyword, for the tests of the
// scanner internals.
@testable import HCL

private let checkInvalidTokensCases: [(input: String, wantSummary: String, wantDetail: String)] = [
  (
    "block “invalid” {}",
    "Invalid character",
    "\"Curly quotes\" are not valid here. These can sometimes be inadvertently introduced when sharing code via documents or discussion forums. It might help to replace the character with a \"straight quote\"."
  ),
  (
    "block 'invalid' {}",
    "Invalid character",
    "Single quotes are not valid. Use double quotes (\") to enclose strings."
  ),
  (
    "block `invalid` {}",
    "Invalid character",
    "The \"`\" character is not valid. To create a multi-line string, use the \"heredoc\" syntax, like \"<<EOT\"."
  ),
  (
    "foo = a & b",
    "Unsupported operator",
    "Bitwise operators are not supported. Did you mean boolean AND (\"&&\")?"
  ),
  (
    "foo = a | b",
    "Unsupported operator",
    "Bitwise operators are not supported. Did you mean boolean OR (\"||\")?"
  ),
  (
    "foo = ~a",
    "Unsupported operator",
    "Bitwise operators are not supported. Did you mean boolean NOT (\"!\")?"
  ),
]

private func lexConfig(_ input: String) -> HCLDiagnostics {
  HCLSyntax.lexConfiguration(
    Array(input.utf8), filename: "", start: .initial
  )
  .diagnostics
}

@Suite struct HCLSyntaxTokenTests {
  @Test("TestCheckInvalidTokensTest", arguments: checkInvalidTokensCases)
  func checkInvalidTokens(
    _ testCase: (input: String, wantSummary: String, wantDetail: String)
  ) {
    let diagnostics = lexConfig(testCase.input)
    let found = diagnostics.contains {
      $0.severity == .error && $0.summary == testCase.wantSummary
        && $0.detail == testCase.wantDetail
    }
    #expect(found, "wrong errors: \(diagnostics)")
  }

  // Each kind of invalid token gives its diagnostic, and the
  // repeats are limited as in Go HCL.
  @Test func checkInvalidTokensLimits() {
    let diagnostics = lexConfig("a ; b ; \"x\ny\" ` ` ` ` ' ' ' ' & & & & & € \u{2}")
    let summaries = diagnostics.map(\.summary)
    #expect(summaries.filter { $0 == "Unsupported operator" }.count == 4)
    #expect(diagnostics.filter { $0.detail.hasPrefix("The \";\"") }.count == 1)
    #expect(diagnostics.filter { $0.detail.hasPrefix("The \"`\"") }.count == 2)
    #expect(diagnostics.filter { $0.detail.hasPrefix("Single quotes") }.count == 2)
    #expect(summaries.filter { $0 == "Invalid multi-line string" }.count == 1)
    #expect(
      diagnostics.filter { $0.detail == "This character is not used within the language." }.count
        == 2)
  }

  @Test func checkInvalidTokensOthers() {
    func token(_ type: HCLSyntax.TokenType, _ bytes: [UInt8] = []) -> HCLSyntax.Token {
      HCLSyntax.Token(type: type, bytes: bytes[...], range: HCLRange.unknown)
    }
    let diagnostics = HCLSyntax.checkInvalidTokens([
      token(.starStar), token(.starStar), token(.tabs), token(.tabs), token(.badUTF8),
      token(.badUTF8), token(.bitwiseXor),
    ])
    #expect(
      diagnostics.map(\.detail) == [
        "\"**\" is not a supported operator. Exponentiation is not supported as an operator.",
        "Tab characters may not be used. The recommended indentation style is two spaces per indent.",
        "All input files must be UTF-8 encoded. Ensure that UTF-8 encoding is selected in your editor.",
        "Bitwise operators are not supported.",
      ])
  }

  @Test func tokenText() {
    let tokens = HCLSyntax.lexConfiguration(Array("a = \"é\"".utf8), filename: "").value
    #expect(tokens.map(\.text) == ["a", "=", "\"", "é", "\"", ""])
    #expect("\(tokens[1].type)" == "equal")
  }

  @Test func keywords() {
    let tokens = HCLSyntax.scanTokens(
      Array("for \"for\" fork".utf8), filename: "", start: .initial, mode: .normal)
    #expect(tokens[0].keyword == .for)
    #expect(tokens[2].keyword != .for)
    #expect(tokens[4].keyword != .for)
    #expect(tokens[0].keyword != .in)
  }

  @Test func opensFlushHeredoc() {
    let flush = HCLSyntax.scanTokens(
      Array("<<-EOT\nEOT\n".utf8), filename: "", start: .initial, mode: .normal)
    let plain = HCLSyntax.scanTokens(
      Array("<<EOT\nEOT\n".utf8), filename: "", start: .initial, mode: .normal)
    #expect(HCLSyntax.tokenOpensFlushHeredoc(flush[0]))
    #expect(!HCLSyntax.tokenOpensFlushHeredoc(plain[0]))
    #expect(!HCLSyntax.tokenOpensFlushHeredoc(plain[1]))
  }
}
