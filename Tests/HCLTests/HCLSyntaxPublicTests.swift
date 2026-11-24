// There are no cases for "\x80" and "a\x80". They are not valid UTF-8, and
// a Swift string cannot hold them.

import HCL
import Testing

private let validIdentifierCases: [(input: String, want: Bool)] = [
  ("", false),
  ("hello", true),
  ("hello.world", false),
  ("hello ", false),
  (" hello", false),
  ("hello\n", false),
  ("hello world", false),
  ("aws_instance", true),
  ("aws.instance", false),
  ("foo-bar", true),
  ("foo--bar", true),
  ("foo_", true),
  ("foo-", true),
  ("_foobar", true),
  ("-foobar", false),
  ("blah1", true),
  ("blah1blah", true),
  ("1blah1blah", false),
  ("héllo", true),  // combining acute accent
  ("Χαίρετε", true),
  ("звать", true),
  ("今日は", true),
]

@Suite struct HCLSyntaxPublicTests {
  @Test("TestValidIdentifier", arguments: validIdentifierCases)
  func validIdentifier(_ test: (input: String, want: Bool)) {
    #expect(HCLSyntax.isValidIdentifier(test.input) == test.want)
  }

  // The lexer functions give the tokens and the diagnostics of
  // invalid tokens.
  @Test func lex() {
    let (tokens, diagnostics) = HCLSyntax.lexConfiguration(Array("a = `b`".utf8), filename: "f")
      .pair
    #expect(
      tokens.map(\.type) == [.identifier, .equal, .backtick, .identifier, .backtick, .endOfFile])
    #expect(diagnostics.map(\.summary) == ["Invalid character"])
    #expect(tokens[0].range.filename == "f")

    let expression = HCLSyntax.lexConfiguration(Array("a\n".utf8), filename: "")
    #expect(expression.value.map(\.type) == [.identifier, .newline, .endOfFile])

    let template = HCLSyntax.lexTemplate(
      Array("a ${b}".utf8), filename: "", start: HCLPosition(line: 3, column: 1, byte: 10))
    #expect(
      template.value.map(\.type) == [
        .stringLiteral, .templateInterpolation, .identifier, .templateSequenceEnd, .endOfFile,
      ])
    #expect(template.value[0].range.start == HCLPosition(line: 3, column: 1, byte: 10))
    #expect(template.diagnostics.isEmpty)
  }
}
