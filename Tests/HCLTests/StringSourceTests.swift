import Cty
import HCL
import Testing

@Suite struct StringSourceTests {
  @Test("Each parser reads source from a string")
  func stringSources() throws {
    let file = try HCLSyntax.parseConfiguration("a = 1", filename: "a.hcl").get()
    #expect(file.bytes == Array("a = 1".utf8))
    #expect(
      try HCLSyntax.parseExpression("1 + 1", filename: "a.hcl").get().evaluate().get() == 2)
    #expect(
      try HCLSyntax.parseTemplate("a ${1}", filename: "a.hcl").get().evaluate().get() == "a 1")
    #expect(HCLSyntax.parseAbsoluteTraversal("a.b", filename: "").value?.rootName == "a")
    #expect(
      HCLSyntax.parseAbsoluteTraversalPattern("a[*]", filename: "").value?.isPattern == true)
    #expect(!HCLJSON.parseConfiguration(#"{"a": 1}"#, filename: "a.json").diagnostics.hasErrors)
    #expect(try HCLJSON.parseExpression("[1]", filename: "").get().evaluate().get() == .tuple([1]))

    var parser = HCLParser()
    #expect(parser.parse("a = 1", filename: "a.hcl").value != nil)
    #expect(!parser.parse("{}", filename: "b", as: .json).diagnostics.hasErrors)
    #expect(parser.files.keys.sorted() == ["a.hcl", "b"])
  }

  @Test("Only a literal token has a decoded string")
  func decodedString() {
    let tokens = HCLSyntax.lexConfiguration(Array(#""a\tb""#.utf8), filename: "").value
    #expect(tokens.map { $0.decodedString?.value } == [nil, "a\tb", nil, nil])
  }
}
