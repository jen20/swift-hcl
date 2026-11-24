// The tests that change bodies are in HCLWriteASTBodyEditTests.swift.

import HCL
import HCLWrite
import Testing

private func attributeTokens(_ name: String, _ value: String) -> [TokenFixture] {
  [
    tok(.identifier, name, 0), tok(.equal, "=", 1), tok(.numberLiteral, value, 1),
    tok(.newline, "\n", 0),
  ]
}

private let getAttributeCases: [(source: String, name: String, want: [TokenFixture]?)] = [
  ("", "a", nil),
  ("a = 1\n", "a", attributeTokens("a", "1")),
  ("a = 1\nb = 1\nc = 1\n", "a", attributeTokens("a", "1")),
  ("a = 1\nb = 2\nc = 3\n", "b", attributeTokens("b", "2")),
  ("a = 1\nb = 2\nc = 3\n", "c", attributeTokens("c", "3")),
  (
    "a = 1\n# b is a b\nb = 2\nc = 3\n", "b",
    // A lead comment, so part of the attribute.
    [tok(.comment, "# b is a b\n", 0)] + attributeTokens("b", "2")
  ),
  ("a = 1\n# not attached to a or b\n\nb = 2\nc = 3\n", "b", attributeTokens("b", "2")),
]

private let firstMatchingBlockSource = """
  a = "b"
  service {
    attr0 = "val0"
  }
  service "label1" {
    attr1 = "val1"
  }
  service "label1" "label2" {
    attr2 = "val2"
  }
  parent {
    attr3 = "val3"
    child {
      attr4 = "val4"
    }
  }

  """

private let firstMatchingBlockCases: [(type: String, labels: [String], want: String)] = [
  ("service", [], "service {\n  attr0 = \"val0\"\n}\n"),
  ("service", ["label1"], "service \"label1\" {\n  attr1 = \"val1\"\n}\n"),
  ("service", ["label1", "label2"], "service \"label1\" \"label2\" {\n  attr2 = \"val2\"\n}\n"),
  ("parent", [], "parent {\n  attr3 = \"val3\"\n  child {\n    attr4 = \"val4\"\n  }\n}\n"),
  ("hoge", [], ""),
  ("hoge", ["label1"], ""),
  ("service", ["label2"], ""),
  ("service", ["label2", "label1"], ""),
  ("child", [], ""),
]

@Suite struct HCLWriteASTBodyTests {
  @Test("TestBodyGetAttribute", arguments: getAttributeCases)
  func getAttribute(_ test: (source: String, name: String, want: [TokenFixture]?)) throws {
    let file = try mustParseConfig(test.source)
    let attribute = file.body.attribute(named: test.name)
    #expect(attribute?.tokens == test.want.map(tokens))
  }

  @Test("TestBodyFirstMatchingBlock", arguments: firstMatchingBlockCases)
  func firstBlock(_ test: (type: String, labels: [String], want: String)) throws {
    let file = try mustParseConfig(firstMatchingBlockSource)
    let block = file.body.firstBlock(type: test.type, labels: test.labels)
    #expect(block.map { text($0.tokens) } ?? "" == test.want)
  }
}
