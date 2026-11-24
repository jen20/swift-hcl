// Input nested deeper, or lists longer, than a recursive parse,
// token build, variable search or release can handle.

import HCLWrite
import Testing

private let depth = 100_000

private func repeated(_ text: String, _ count: Int = depth) -> String {
  String(repeating: text, count: count)
}

/// Parses the source, checks that its tokens print back the same, and gives
/// the file. The file is released when the caller lets it go.
private func roundTrip(_ source: String) throws -> HCLWrite.File {
  let file = try mustParseConfig(source)
  #expect(file.bytes == Array(source.utf8))
  return file
}

@Suite struct HCLWriteDeepNestingTests {
  @Test func deeplyNestedBlocks() throws {
    let file = try roundTrip(
      repeated("a {\n") + "x = 1\n" + repeated("}\n"))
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
    let file = try roundTrip(
      (0..<depth).map { "a\($0) = 1\n" }.joined())
    #expect(file.body.attributes.count == depth)
  }

  @Test func longTuple() throws {
    let file = try roundTrip("x = [" + repeated("v, ") + "]\n")
    let expression = try #require(file.body.attribute(named: "x")).expression
    #expect(expression.variables.count == depth)
  }
}
