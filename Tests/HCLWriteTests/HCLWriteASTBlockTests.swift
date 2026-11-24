// The tests that change blocks are in HCLWriteASTBlockEditTests.swift.

import HCLWrite
import Testing

private let labelsCases: [(source: String, want: [String])] = [
  ("\nnolabel {\n}\n", []),
  ("\nquoted \"label1\" {\n}\n", ["label1"]),
  ("\nquoted \"label1\" \"label2\" {\n}\n", ["label1", "label2"]),
  ("\nquoted \"label1\" /* foo */ \"label2\" {\n}\n", ["label1", "label2"]),
  ("\nunquoted label1 {\n}\n", ["label1"]),
  ("\nunquoted label1 /* foo */ label2 {\n}\n", ["label1", "label2"]),
  ("\nmixed label1 \"label2\" {\n}\n", ["label1", "label2"]),
  ("\nescape \"\\u0041\" {\n}\n", ["\u{0041}"]),
  ("\nblank \"\" {\n}\n", [""]),
]

private let leadCommentsCases: [(source: String, want: String)] = [
  ("# block comment\nblock \"test\" {}\n", "# block comment\n"),
  ("// block comment\nblock \"test\" {}\n", "// block comment\n"),
  (
    "// block comment\n// that goes on a bit\n// for fun\nblock \"test\" {}\n",
    "// block comment\n// that goes on a bit\n// for fun\n"
  ),
  // Terraform accepts multi-line Go-style comments, but hclwrite does not
  // support them well.
  ("/* multiline\ncomment\n*/\nblock \"test\" {}\n", ""),
  ("/* multiline\ncomment\n*/\nblock \"test\" {}\n", ""),
  ("/* multiline comment, single line */\nblock \"test\" {}\n", ""),
]

@Suite struct HCLWriteASTBlockTests {
  @Test("TestBlockType")
  func type() throws {
    let file = try mustParseConfig("\nservice {\n  attr0 = \"val0\"\n}\n")
    let block = try #require(file.body.blocks.first)
    #expect(block.type == "service")
  }

  @Test("TestBlockLabels", arguments: labelsCases)
  func labels(_ test: (source: String, want: [String])) throws {
    let file = try mustParseConfig(test.source)
    let block = try #require(file.body.blocks.first)
    #expect(block.labels == test.want)
  }

  @Test("TestBlockLeadComments", arguments: leadCommentsCases)
  func leadComments(_ test: (source: String, want: String)) throws {
    let file = try mustParseConfig(test.source)
    let block = try #require(file.body.firstBlock(type: "block", labels: ["test"]))
    #expect(text(block.leadComments) == test.want)
  }
}
