// The tests use the methods of HCLFile, which call the methods of
// HCLSyntax.Body.

import HCL
import Testing

private func parse(_ source: String) -> HCLFile {
  // The tests use the configuration that the parser recovers, so they
  // ignore the diagnostics.
  HCLSyntax.parseConfiguration(
    Array(source.utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
  ).value
}

/// The subtest name: each space becomes an underscore.
private func subtest(_ name: String) -> String {
  String(name.map { $0 == " " ? "_" : $0 })
}

private let blocksAtPosCases: [(String, String, Int, [String])] = [
  ("empty", "", 0, []),
  ("spaces", "    ", 1, []),
  ("single in header", "foo {}", 1, ["foo"]),
  ("single in body", "foo {    }", 7, ["foo"]),
  (
    "single in body with unselected nested",
    """

    \t\t\tfoo {

    \t\t\t\tbar {

    \t\t\t\t}
    \t\t\t}
    \t\t\t
    """, 10, ["foo"]
  ),
  (
    "single in body with unselected sibling",
    """

    \t\t\tfoo {  }
    \t\t\tbar {  }
    \t\t\t
    """, 10, ["foo"]
  ),
  (
    "selected nested two levels",
    """

    \t\t\tfoo {
    \t\t\t\tbar {

    \t\t\t\t}
    \t\t\t}
    \t\t\t
    """, 20, ["foo", "bar"]
  ),
  (
    "selected nested three levels",
    """

    \t\t\tfoo {
    \t\t\t\tbar {
    \t\t\t\t\tbaz {

    \t\t\t\t\t}
    \t\t\t\t}
    \t\t\t}
    \t\t\t
    """, 31, ["foo", "bar", "baz"]
  ),
  (
    "selected nested three levels with unselected sibling after",
    """

    \t\t\tfoo {
    \t\t\t\tbar {
    \t\t\t\t\tbaz {

    \t\t\t\t\t}
    \t\t\t\t}
    \t\t\t\tnot_wanted {}
    \t\t\t}
    \t\t\t
    """, 31, ["foo", "bar", "baz"]
  ),
  (
    "selected nested three levels with unselected sibling before",
    """

    \t\t\tfoo {
    \t\t\t\tnot_wanted {}
    \t\t\t\tbar {
    \t\t\t\t\tbaz {

    \t\t\t\t\t}
    \t\t\t\t}
    \t\t\t}
    \t\t\t
    """, 49, ["foo", "bar", "baz"]
  ),
  ("unterminated", "foo {    ", 7, ["foo"]),
  (
    "unterminated nested",
    """

    \t\t\tfoo {
    \t\t\t\tbar {
    \t\t\t}
    \t\t\t
    """, 16, ["foo", "bar"]
  ),
  // A position in a label is in the range of the block.
  ("no braces with label newline", "customblock \"fi\"\n", 13, ["customblock"]),
  ("no braces two labels newline", "resource \"aws_instance\" \"foo\"\n", 25, ["resource"]),
  ("no braces two labels eof", "resource \"aws_instance\" \"foo\"", 25, ["resource"]),
]

@Test("TestBlocksAtPos", arguments: blocksAtPosCases)
private func blocksAtPos(_ name: String, _ source: String, _ byte: Int, _ wantTypes: [String]) {
  let file = parse(source)
  let position = HCLPosition(line: 0, column: 0, byte: byte)
  let blocks = file.blocks(at: position)
  let outermost = file.outermostBlock(at: position)
  let innermost = file.innermostBlock(at: position)

  #expect(blocks.map(\.type) == wantTypes)
  #expect(outermost?.type == wantTypes.first)
  #expect(innermost?.type == wantTypes.last)
}

private let attributeAtPosCases: [(String, String, Int, String?)] = [
  ("empty", "", 0, nil),
  ("top-level", "foo = 1", 0, "foo"),
  (
    "top-level with ignored sibling after",
    """

    \t\t\tfoo = 1
    \t\t\tbar = 2
    \t\t\t
    """, 6, "foo"
  ),
  (
    "top-level ignored sibling before",
    """

    \t\t\tfoo = 1
    \t\t\tbar = 2
    \t\t\t
    """, 17, "bar"
  ),
  (
    "nested",
    """

    \t\t\tfoo {
    \t\t\t\tbar = 2
    \t\t\t}
    \t\t\t
    """, 17, "bar"
  ),
  (
    "nested in unterminated block",
    """

    \t\t\tfoo {
    \t\t\t\tbar = 2
    \t\t\t
    """, 17, "bar"
  ),
]

@Test("TestAttributeAtPos", arguments: attributeAtPosCases)
private func attributeAtPos(_ name: String, _ source: String, _ byte: Int, _ wantName: String?) {
  let got = parse(source).attribute(at: HCLPosition(line: 0, column: 0, byte: byte))
  #expect(got?.name == wantName)
}

private let outermostExprAtPosCases: [(String, String, Int, String?)] = [
  ("empty", "", 0, nil),
  ("simple bool", "a = true", 6, "true"),
  ("simple reference", "a = blah", 6, "blah"),
  ("attribute reference", "a = blah.foo", 6, "blah.foo"),
  ("parens", "a = (1 + 1)", 6, "(1 + 1)"),
  ("tuple cons", "a = [1, 2, 3]", 5, "[1, 2, 3]"),
  ("function call", "a = foom(\"a\")", 10, "foom(\"a\")"),
]

@Test("TestOutermostExprAtPos", arguments: outermostExprAtPosCases)
private func outermostExprAtPos(
  _ name: String, _ source: String, _ byte: Int, _ wantSource: String?
) {
  let input = Array(source.utf8)
  let got = parse(source).outermostExpression(at: HCLPosition(line: 0, column: 0, byte: byte))
  let gotSource = got.map { String(decoding: input[$0.range] ?? [], as: UTF8.self) }
  #expect(gotSource == wantSource)
}
