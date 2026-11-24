import HCLWrite
import Testing

private let leadCommentsCases: [(name: String, source: String, want: String)] = [
  ("basic comment", "\n# comment\ntest_attribute = foo\n", "# comment\n"),
  (
    "basic multiline comment",
    "\n# multi-line\n# comment (singe comment formatting)\ntest_attribute = foo\n",
    "# multi-line\n# comment (singe comment formatting)\n"
  ),
  ("go formatted comment", "\n// comment\ntest_attribute = foo\n", "// comment\n"),
  (
    "go formatted multi-line comment",
    "\n/* \n\tgo-style multi-line \n\tcomment \n*/\ntest_attribute = foo\n",
    ""  // unsupported
  ),
]

private let lineCommentsCases: [(source: String, want: String)] = [
  ("\ntest_attribute = foo # comment\n", " # comment\n"),
  ("\ntest_attribute = foo // comment\n", " // comment\n"),
  (
    "\ntest_attribute = foo # multi-line\n\t\t\t\t\t # comment (invalid)\n",
    // A known limitation: the lines of further single-line comments are
    // dropped.
    " # multi-line\n"
  ),
  (
    "\ntest_attribute = foo /* multi-line\n                        comment in a weird place\n"
      + "                     */\n",
    // All the spaces are kept.
    " /* multi-line\n                        comment in a weird place\n                     */"
  ),
]

@Suite struct HCLWriteASTAttributeTests {
  @Test("TestAttributeLeadComments", arguments: leadCommentsCases)
  func leadComments(_ test: (name: String, source: String, want: String)) throws {
    let file = try mustParseConfig(test.source)
    let attribute = try #require(file.body.attributes["test_attribute"])
    #expect(text(attribute.leadComments) == test.want)
  }

  @Test("TestAttributeLineComments", arguments: lineCommentsCases)
  func lineComments(_ test: (source: String, want: String)) throws {
    let file = try mustParseConfig(test.source)
    let attribute = try #require(file.body.attributes["test_attribute"])
    #expect(text(attribute.lineComments) == test.want)
  }
}
