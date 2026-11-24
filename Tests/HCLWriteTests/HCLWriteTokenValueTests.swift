import HCL
import HCLWrite
import Testing

/// The tokens of `[`, a line with `1,`, and `]`, with no spaces.
private let multiLineTuple: HCLWrite.TokenSequence = [
  HCLWrite.Token(type: .openBracket, bytes: Array("[".utf8)),
  HCLWrite.Token(type: .newline, bytes: Array("\n".utf8)),
  HCLWrite.Token(type: .numberLiteral, bytes: Array("1".utf8)),
  HCLWrite.Token(type: .comma, bytes: Array(",".utf8)),
  HCLWrite.Token(type: .newline, bytes: Array("\n".utf8)),
  HCLWrite.Token(type: .closeBracket, bytes: Array("]".utf8)),
]

@Suite struct HCLWriteTokenValueTests {
  @Test("One token list set at two depths is indented for each depth")
  func sameTokensAtTwoDepths() throws {
    let file = try mustParseConfig("a {\n}\n")
    let block = try #require(file.body.blocks.first)
    let tokens = multiLineTuple
    file.body.setAttribute("x", rawTokens: tokens)
    block.body.setAttribute("y", rawTokens: tokens)

    let got = String(decoding: file.bytes, as: UTF8.self)
    #expect(got == "a {\n  y = [\n    1,\n  ]\n}\nx = [\n  1,\n]\n")
  }

  @Test("Formatting the file does not change the tokens that the caller gave")
  func callerTokensDoNotChange() throws {
    let file = try mustParseConfig("a {\n}\n")
    var tokens = multiLineTuple
    try #require(file.body.blocks.first).body.setAttribute("y", rawTokens: tokens)
    _ = file.bytes

    #expect(tokens == multiLineTuple)
    tokens[2].bytes = Array("2".utf8)
    #expect(String(decoding: file.bytes, as: UTF8.self) == "a {\n  y = [\n    1,\n  ]\n}\n")
  }

  @Test("A change to the tokens that a getter returns does not change the file")
  func getterTokensAreCopies() throws {
    let file = try mustParseConfig("# lead\na = 1\n")
    let attribute = try #require(file.body.attribute(named: "a"))
    var comments = attribute.leadComments
    comments[0].bytes = Array("# changed\n".utf8)

    #expect(String(decoding: file.bytes, as: UTF8.self) == "# lead\na = 1\n")
  }

  @Test("Reading the bytes of a file does not change the spaces in the tree")
  func bytesDoesNotFormatTheTree() throws {
    let file = try mustParseConfig("a   =   1\n")
    #expect(String(decoding: file.bytes, as: UTF8.self) == "a = 1\n")
    #expect(String(decoding: file.tokens.bytes, as: UTF8.self) == "a   =   1\n")
  }
}
