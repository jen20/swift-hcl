import HCL
import HCLWrite
import Testing

@Suite struct TokenSequenceTests {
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
