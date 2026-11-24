import Cty
import Foundation
import HCL
import TestSupport
import Testing

@Test("TestParse_nonObject")
private func jsonparseNonObject() {
  let (file, diagnostics) = HCLJSON.parseConfiguration(Array("true".utf8), filename: "").pair
  #expect(diagnostics.count == 1)
  // The body is a placeholder object. Its
  // content is empty, with no second error.
  #expect(file.body.isJSON)
  let (attributes, attributeDiagnostics) = file.body.attributesOnly().pair
  #expect(attributes.isEmpty)
  #expect(attributeDiagnostics.isEmpty)
}

private func greeting(_ source: String) -> CtyValue? {
  let (file, diagnostics) = HCLJSON.parseConfiguration(Array(source.utf8), filename: "").pair
  #expect(diagnostics.isEmpty)
  let (attributes, attributeDiagnostics) = file.body.attributesOnly().pair
  #expect(attributeDiagnostics.isEmpty)
  guard
    let (value, valueDiagnostics) = attributes["greeting"]?.expression.evaluate(
      in: HCLEvaluationContext()
    ).pair
  else { return nil }
  #expect(valueDiagnostics.isEmpty)
  return value
}

@Test("TestParseTemplate")
private func jsonparseTemplate() {
  #expect(greeting(#"{"greeting": "hello ${\"world\"}"}"#) == .string("hello world"))
}

@Test("TestParseTemplateUnwrap")
private func jsonparseTemplateUnwrap() {
  #expect(greeting(#"{"greeting": "${true}"}"#) == .true)
}

@Test("TestParse_malformed")
private func jsonparseMalformed() {
  let source = """
    {
      "http_proxy_url: "http://xxxxxx",
    }
    """
  let (_, diagnostics) = HCLJSON.parseConfiguration(Array(source.utf8), filename: "").pair
  #expect(diagnostics.count == 2)
  #expect(diagnostics.description.contains("Missing property value colon"))
}

@Test("TestParseWithStartPos")
private func jsonparseWithStartPosition() {
  let source = """
    {
      "foo": {
        "bar": "baz"
      }
    }
    """
  let part = """
    {
        "bar": "baz"
      }
    """
  let (file, diagnostics) = HCLJSON.parseConfiguration(Array(source.utf8), filename: "").pair
  let (partFile, partDiagnostics) = HCLJSON.parseConfiguration(
    Array(part.utf8), filename: "", start: HCLPosition(line: 2, column: 10, byte: 0)
  ).pair
  #expect(diagnostics.isEmpty)
  #expect(partDiagnostics.isEmpty)

  let (content, contentDiagnostics) = file.body.content(
    matching: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "foo")])
  ).pair
  #expect(contentDiagnostics.isEmpty)
  let (attributes, attributeDiagnostics) = content.blocks[0].body.attributesOnly().pair
  #expect(attributeDiagnostics.isEmpty)
  let (partAttributes, partAttributeDiagnostics) = partFile.body.attributesOnly().pair
  #expect(partAttributeDiagnostics.isEmpty)
  #expect(
    attributes["bar"]?.expression.range.description
      == partAttributes["bar"]?.expression.range.description)
}

@Test(
  "TestParseExpression",
  arguments: [
    (#""hello""#, #"cty.StringVal("hello")"#),
    (#""hello ${noun}""#, #"cty.StringVal("hello world")"#),
    ("true", "cty.True"),
    ("false", "cty.False"),
    ("1", "cty.NumberIntVal(1)"),
    ("{}", "cty.EmptyObjectVal"),
    (
      #"{"foo":"bar","baz":1}"#,
      #"cty.ObjectVal(map[string]cty.Value{"baz":cty.NumberIntVal(1), "foo":cty.StringVal("bar")})"#
    ),
    ("[]", "cty.EmptyTupleVal"),
    (
      #"["1",2,3]"#,
      #"cty.TupleVal([]cty.Value{cty.StringVal("1"), cty.NumberIntVal(2), cty.NumberIntVal(3)})"#
    ),
  ])
private func parseExpression(_ input: String, _ want: String) {
  let (expression, diagnostics) = HCLJSON.parseExpression(Array(input.utf8), filename: "").pair
  #expect(!diagnostics.hasErrors)
  let (value, valueDiagnostics) = expression.evaluate(
    in: HCLEvaluationContext(variables: ["noun": .string("world")])
  ).pair
  #expect(!valueDiagnostics.hasErrors)
  #expect(goText(value) == want)
}

@Test("TestParseExpression_malformed")
private func jsonparseExpressionMalformed() {
  let (expression, diagnostics) = HCLJSON.parseExpression(Array("invalid".utf8), filename: "").pair
  #expect(diagnostics.count == 1)
  #expect(diagnostics.description.contains("Invalid JSON keyword"))
  #expect(expression.isJSON)
}

@Test("TestParseExpressionWithStartPos")
private func jsonparseExpressionWithStartPosition() {
  let source = """
    {
      "foo": "bar"
    }
    """
  let (file, diagnostics) = HCLJSON.parseConfiguration(Array(source.utf8), filename: "").pair
  let (partExpression, partDiagnostics) = HCLJSON.parseExpression(
    Array(#""bar""#.utf8), filename: "", start: HCLPosition(line: 2, column: 10, byte: 0)
  ).pair
  #expect(diagnostics.isEmpty)
  #expect(partDiagnostics.isEmpty)
  let (content, contentDiagnostics) = file.body.content(
    matching: HCLBodySchema(attributes: [HCLAttributeSchema(name: "foo")])
  ).pair
  #expect(contentDiagnostics.isEmpty)
  #expect(
    content.attributes["foo"]?.expression.range.description
      == partExpression.range.description)
}

private let navigationSource = """

  {
    "version": 1,
    "resource": {
      "null_resource": {
        "baz": {
          "id": "foo"
  \t\t\t},
  \t\t\t"boz": [
  \t\t\t\t{
  \t\t\t\t\t"ov": {   }
  \t\t\t\t}
  \t\t\t]
      }
    }
  }

  """

@Test(
  "TestNavigationContextString",
  arguments: [
    (0, nil), (8, nil), (36, "resource"), (60, "resource.null_resource"),
    (89, "resource.null_resource.baz"), (141, "resource.null_resource.boz"),
  ])
private func navigationContextString(_ offset: Int, _ want: String?) {
  let (file, diagnostics) = HCLJSON.parseConfiguration(
    Array(navigationSource.utf8), filename: "test.json"
  ).pair
  #expect(diagnostics.isEmpty)
  #expect(file.body.contextDescription(at: offset) == want)
}
