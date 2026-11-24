import Cty
import HCL
import HCLWrite
import Testing

@Suite struct TokenSequenceTests {
  @Test("A value that source code cannot represent throws with its path")
  func literalErrors() throws {
    let unknown = CtyValue.object(["a": .tuple([.true, .unknown(.string)])])
    #expect {
      try HCLWrite.TokenSequence(literal: unknown)
    } throws: { error in
      (error as? CtyPathError)?.path == .attribute("a").appendingIndex(1)
    }

    let file = HCLWrite.File()
    #expect(throws: CtyPathError.self) {
      try file.body.setAttribute("a", value: .string("secret").marked("sensitive"))
    }
    #expect(file.bytes.isEmpty)
  }

  @Test("The factories put tokens together")
  func factories() throws {
    let names = HCLTraversal("var", path: [.attribute("names"), .index(.number(0))])
    let call = try HCLWrite.TokenSequence.call(
      "concat", .init(names), .init(literal: .tuple([.string("a")])))
    #expect("\(call)" == #"concat(var.names[0], ["a"])"#)

    let expanded = HCLWrite.TokenSequence.call(
      "max", arguments: [.identifier("list")], expandsLastArgument: true)
    #expect("\(expanded)" == "max(list...)")
    #expect(expanded.columns == 12)

    let object = HCLWrite.TokenSequence.object([
      (name: .identifier("a"), value: try .init(literal: .true))
    ])
    #expect("\(object)" == "{\n  a = true\n}")
  }

  @Test("A constructor gives its parts")
  func parts() throws {
    let file = try mustParseConfig("x = f(a.b, c...)\ny = [d, 2]\n")
    let call = try #require(file.body.attribute(named: "x")?.expression.functionCall)
    #expect(call.name == "f")
    #expect(call.expandsLastArgument)
    #expect(call.arguments.map { $0.variables.map(\.rootName) } == [["a"], ["c"]])

    let attribute = try #require(file.body.attribute(named: "y"))
    #expect(attribute.name == "y")
    guard case .tuple(let tuple) = attribute.expression.kind else {
      Issue.record("not a tuple")
      return
    }
    #expect(tuple.elements.map { trimSpace("\($0)") } == ["d", "2"])
  }

  @Test("Source can be a string")
  func stringSource() throws {
    #expect(HCLWrite.format("a=1\nbcd   = 2\n") == "a   = 1\nbcd = 2\n")
    let file = try #require(HCLWrite.parseConfiguration("a=1\n", filename: "a.hcl").value)
    #expect("\(file)" == "a = 1\n")
    let expression = HCLWrite.parseExpression("[1]", filename: "a.hcl").value
    #expect(expression.map { "\($0)" } == "[1]")
  }
}
