// Input nested deeper, or lists longer, than a recursive parse,
// token build, variable search, token generation or release can handle.

import Cty
import HCLWrite
import Testing

private let depth = 100_000

private func repeated(_ text: String, _ count: Int = depth) -> String {
  String(repeating: text, count: count)
}

/// Parses the source, checks that its tokens print back the same, and gives
/// the file. The file is released when the caller lets it go. If the source
/// is in the canonical layout, it also checks that the formatted file is the
/// same.
private func roundTrip(_ source: String, canonical: Bool = true) throws -> HCLWrite.File {
  let file = try mustParseConfig(source)
  #expect(file.tokens.bytes == Array(source.utf8))
  if canonical {
    #expect(file.bytes == Array(source.utf8))
  }
  return file
}

@Suite struct HCLWriteDeepNestingTests {
  @Test func deeplyNestedBlocks() throws {
    // The canonical layout indents each level by two spaces, which is
    // 10^10 bytes at this depth, so the source is not canonical.
    let file = try roundTrip(
      repeated("a {\n") + "x = 1\n" + repeated("}\n"), canonical: false)
    var body = file.body
    for _ in 0..<depth {
      body = try #require(body.blocks.first).body
    }
    #expect(body.attribute(named: "x") != nil)
  }

  @Test func deeplyNestedTuples() throws {
    let file = try roundTrip("x = " + repeated("[") + "v" + repeated("]") + "\n")
    let expression = try #require(file.body.attribute(named: "x")).expression
    #expect(expression.variables.count == 1)
  }

  @Test func deeplyNestedFunctionCalls() throws {
    let file = try roundTrip("x = " + repeated("f(") + "v" + repeated(")") + "\n")
    let expression = try #require(file.body.attribute(named: "x")).expression
    #expect(expression.functionCall?.name == "f")
    #expect(expression.variables.count == 1)
  }

  @Test func deeplyNestedObjects() throws {
    let file = try roundTrip("x = " + repeated("{ k = ") + "v" + repeated(" }") + "\n")
    let expression = try #require(file.body.attribute(named: "x")).expression
    #expect(expression.variables.count == 1)
  }

  @Test func manyAttributes() throws {
    // The formatter aligns the equals signs after the longest name, a99999.
    let file = try roundTrip(
      (0..<depth).map { index in
        let name = "a\(index)"
        return name + String(repeating: " ", count: 7 - name.count) + "= 1\n"
      }.joined())
    #expect(file.body.attributes.count == depth)
  }

  @Test func longTuple() throws {
    let file = try roundTrip("x = [" + repeated("v, ") + "]\n")
    let expression = try #require(file.body.attribute(named: "x")).expression
    #expect(expression.variables.count == depth)
  }

  @Test func deeplyNestedTupleValue() throws {
    var value = CtyValue.emptyTuple
    for _ in 0..<depth {
      value = .tuple([value])
    }
    let tokens = try HCLWrite.TokenSequence(literal: value)
    #expect(tokens.count == 2 * (depth + 1))
    #expect(Array(tokens.bytes.prefix(3)) == Array("[[[".utf8))
  }

  @Test func deeplyNestedObjectValue() throws {
    var value = CtyValue.true
    for _ in 0..<depth {
      value = .object(["k": value])
    }
    let tokens = try HCLWrite.TokenSequence(literal: value)
    // Each level is "{", newline, "k", "=", the value, newline and "}".
    #expect(tokens.count == 6 * depth + 1)
  }

  @Test func deeplyNestedNewBlocks() throws {
    let file = HCLWrite.File()
    var body = file.body
    for _ in 0..<depth {
      body = body.appendBlock(type: "a", labels: []).body
    }
    try body.setAttribute("x", value: .number(1))
    // Each block is "a", "{", newline, "}" and newline. The attribute is
    // "x", "=", "1" and newline.
    #expect(file.tokens.count == 5 * depth + 4)
  }
}
