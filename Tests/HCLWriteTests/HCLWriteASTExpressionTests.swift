import HCL
import HCLWrite
import Testing

private let variablesObjectConsCases: [(source: String, variables: [String], renamed: String)] = [
  ("a = { k = old.x }\n", ["old.x"], "a = { k = new.x }\n"),
  (
    "a = {\n  k = old.x\n  j = old.y\n}\n", ["old.x", "old.y"],
    "a = {\n  k = new.x\n  j = new.y\n}\n"
  ),
  ("a = { k = { j = old.x } }\n", ["old.x"], "a = { k = { j = new.x } }\n"),
  ("a = { k = [old.x] }\n", ["old.x"], "a = { k = [new.x] }\n"),
  ("a = { k = f(old.x) }\n", ["old.x"], "a = { k = f(new.x) }\n"),
  ("a = { \"k\" = old.x }\n", ["old.x"], "a = { \"k\" = new.x }\n"),
  ("a = { old = 1 }\n", [], "a = { old = 1 }\n"),
  ("a = { (old.x) = 1 }\n", ["old.x"], "a = { (new.x) = 1 }\n"),
  ("a = { k = 1 }\n", [], "a = { k = 1 }\n"),
]

/// The string without white space at its ends.
private func trimmingSpace(_ string: String) -> String {
  String(string.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
}

@Suite struct HCLWriteASTExpressionTests {
  @Test("TestExpressionVariablesObjectCons", arguments: variablesObjectConsCases)
  func variablesObjectCons(_ test: (source: String, variables: [String], renamed: String)) throws {
    let file = try mustParseConfig(test.source)
    let expression = try #require(file.body.attribute(named: "a")).expression

    let got = expression.variables.map {
      trimmingSpace(text($0.tokens))
    }
    #expect(got == test.variables)

    let (nativeFile, nativeDiagnostics) = HCLSyntax.parseConfiguration(
      Array(test.source.utf8), filename: ""
    ).pair
    #expect(!nativeDiagnostics.hasErrors)
    let nativeBody = try #require(nativeFile.body as? HCLSyntax.Body)
    let nativeExpression = try #require(nativeBody.attributes["a"]).expression
    #expect(expression.variables.count == nativeExpression.variables.count)

    expression.renameVariablePrefix(["old"], to: ["new"])
    #expect(String(decoding: file.bytes, as: UTF8.self) == test.renamed)
  }
}
