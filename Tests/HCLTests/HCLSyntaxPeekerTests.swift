import Testing

// Internal declaration used: HCLSyntax.Peeker. The test drives the
// peeker directly.
@testable import HCL

@Suite struct HCLSyntaxPeekerTests {
  private static let tokens: [HCLSyntax.Token] = [
    .identifier, .comment, .identifier, .comment, .identifier, .newline, .identifier, .newline,
    .identifier, .newline, .endOfFile,
  ].map { HCLSyntax.Token(type: $0, bytes: [], range: HCLRange.unknown) }

  private func readAll(
    _ peeker: inout HCLSyntax.Peeker, popAfter popIndex: Int? = nil
  ) -> [HCLSyntax.TokenType] {
    var gotTypes: [HCLSyntax.TokenType] = []
    var index = 0
    while true {
      let peeked = peeker.peek()
      let read = peeker.read()
      #expect(peeked.type == read.type, "mismatched Peek \(peeked) and Read \(read)")
      gotTypes.append(read.type)
      if read.type == .endOfFile { break }
      if index == popIndex { _ = peeker.popIncludeNewlines() }
      index += 1
    }
    return gotTypes
  }

  @Test("TestPeeker") func peeker() {
    var withComments = HCLSyntax.Peeker(Self.tokens, includeComments: true)
    #expect(
      readAll(&withComments) == [
        .identifier, .comment, .identifier, .comment, .identifier, .newline, .identifier, .newline,
        .identifier,
        .newline, .endOfFile,
      ])

    var withoutComments = HCLSyntax.Peeker(Self.tokens, includeComments: false)
    #expect(
      readAll(&withoutComments) == [
        .identifier, .identifier, .identifier, .newline, .identifier, .newline, .identifier,
        .newline, .endOfFile,
      ])

    var noNewlines = HCLSyntax.Peeker(Self.tokens, includeComments: false)
    noNewlines.pushIncludeNewlines(false)
    // The pop happens before the last newline is read.
    #expect(
      readAll(&noNewlines, popAfter: 4) == [
        .identifier, .identifier, .identifier, .identifier, .identifier, .newline, .endOfFile,
      ])
    noNewlines.assertInitialNewlineMode()
  }

  // A comment that ends with a newline reads as that newline
  // when comments are left out and newlines count.
  @Test func commentAsNewline() {
    let tokens = HCLSyntax.scanTokens(
      Array("a # comment\nb".utf8), filename: "", start: .initial, mode: .normal)
    var peeker = HCLSyntax.Peeker(tokens, includeComments: false)
    #expect(peeker.read().type == .identifier)
    let newline = peeker.read()
    #expect(newline.type == .newline)
    #expect(Array(newline.bytes) == [UInt8(ascii: "\n")])
    #expect(newline.range == tokens[1].range)
    #expect(peeker.prevRange == tokens[1].range)
    #expect(peeker.read().type == .identifier)
    #expect(peeker.read().type == .endOfFile)
    #expect(peeker.read().type == .endOfFile)
  }
}
