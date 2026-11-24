// More tests of dynblock. The expected values were checked against
// Go HCL at the pinned version.

import Cty
import HCL
import HCLExtensions
import Testing

private let context = HCLEvaluationContext(variables: [
  "unk": .unknown(.string), "unk_list": .unknown(.list(.string)), "outer": .string("o"),
])

private let schema = HCLBodySchema(blocks: [
  HCLBlockHeaderSchema(type: "b"), HCLBlockHeaderSchema(type: "l", labelNames: ["name"]),
])

private func expandedContent(_ source: String) throws -> (HCLBodyContent, [String]) {
  let (file, parseDiagnostics) = HCLSyntax.parseConfiguration(
    Array(source.utf8), filename: "t.hcl", start: .initial
  ).pair
  try #require(!parseDiagnostics.hasErrors, "\(parseDiagnostics)")
  let (content, diagnostics) = file.body.expandingDynamicBlocks(in: context).content(
    matching: schema
  ).pair
  return (content, diagnostics.map(\.description))
}

private let diagnosticCases: [(String, String)] = [
  (
    "dynamic \"b\" {\n  for_each = \"str\"\n  content {}\n}",
    "t.hcl:2,14-19: Invalid dynamic for_each value; Cannot use a string value in for_each. An iterable collection is required."
  ),
  (
    "dynamic \"b\" {\n  for_each = null\n  content {}\n}",
    "t.hcl:2,14-18: Invalid dynamic for_each value; Cannot use a null value in for_each."
  ),
  (
    "dynamic \"l\" {\n  for_each = [1]\n  labels = [\"a\", \"b\"]\n  content {}\n}",
    "t.hcl:3,18-21: Extraneous dynamic block label; Blocks of type \"l\" require 1 label(s)."
  ),
  (
    "dynamic \"l\" {\n  for_each = [1]\n  labels = []\n  content {}\n}",
    "t.hcl:3,12-14: Insufficient dynamic block labels; Blocks of type \"l\" require 1 label(s)."
  ),
  (
    "dynamic \"b\" {\n  for_each = [1]\n}",
    "t.hcl:1,13-13: Missing dynamic content block; A dynamic block must have a nested block of type \"content\" to describe the body of each generated block."
  ),
  (
    "dynamic \"b\" {\n  for_each = [1]\n  content {}\n  content {}\n}",
    "t.hcl:4,3-10: Extraneous dynamic content block; Only one nested content block is allowed for each dynamic block."
  ),
  (
    "dynamic \"b\" {\n  for_each = [1]\n  iterator = x.y\n  content {}\n}",
    "t.hcl:3,14-17: Invalid dynamic iterator name; Dynamic iterator must be a single variable name."
  ),
  (
    "dynamic \"l\" {\n  for_each = [null]\n  labels = [l.value]\n  content {}\n}",
    "t.hcl:3,13-20: Invalid dynamic block label; Cannot use a null value as a dynamic block label."
  ),
  (
    "dynamic \"l\" {\n  for_each = [unk]\n  labels = [l.value]\n  content {}\n}",
    "t.hcl:3,13-20: Invalid dynamic block label; This value is not yet known. Dynamic block labels must be immediately-known values."
  ),
  (
    "dynamic \"l\" {\n  for_each = [[1]]\n  labels = [l.value]\n  content {}\n}",
    "t.hcl:3,13-20: Invalid dynamic block label; Cannot use this value as a dynamic block label: string required, but have tuple."
  ),
  (
    "dynamic \"other\" {\n  for_each = [1]\n  content {}\n}",
    "t.hcl:1,9-16: Unsupported block type; Blocks of type \"other\" are not expected here."
  ),
  // Differs from Go HCL, which suggests no name for a dynamic block. The
  // suggestion is that of a static block of the same type.
  (
    "dynamic \"bb\" {\n  for_each = [1]\n  content {}\n}",
    "t.hcl:1,9-13: Unsupported block type; Blocks of type \"bb\" are not expected here. Did you mean \"b\"?"
  ),
]

@Test(arguments: diagnosticCases)
func expandDiagnostics(_ source: String, _ want: String) throws {
  let (content, diagnostics) = try expandedContent(source)
  #expect(content.blocks.isEmpty)
  #expect(diagnostics == [want])
}

@Test func expandedAttributesUseTheIteratorAndUnwrap() throws {
  let (content, diagnostics) = try expandedContent(
    "dynamic \"b\" {\n  for_each = {x = \"one\", y = \"two\"}\n  content {\n    v = \"${b.key}-${b.value}-${outer}\"\n  }\n}"
  )
  #expect(diagnostics.isEmpty)
  #expect(content.blocks.map(\.type) == ["b", "b"])
  #expect(content.blocks.map(\.labels) == [[], []])
  var values: [CtyValue] = []
  for block in content.blocks {
    let (inner, innerDiagnostics) = block.body.content(
      matching: HCLBodySchema(attributes: [HCLAttributeSchema(name: "v")])
    ).pair
    #expect(innerDiagnostics.isEmpty)
    let attribute = try #require(inner.attributes["v"])
    let (value, valueDiagnostics) = attribute.expression.evaluate(in: context).pair
    #expect(valueDiagnostics.isEmpty)
    values.append(value)
    // The iterator variable is left out: the wrapper gives it.
    #expect(attribute.expression.variables.map(\.rootName) == ["outer"])
    #expect(attribute.expression.unwrapped is HCLSyntax.TemplateExpression)
  }
  #expect(values == [.string("x-one-o"), .string("y-two-o")])
}

@Test func unknownForEachGivesUnknownBody() throws {
  let (content, diagnostics) = try expandedContent(
    "dynamic \"b\" {\n  for_each = unk_list\n  content {\n    v = 1\n  }\n}")
  #expect(diagnostics.isEmpty)
  let block = try #require(content.blocks.first)
  #expect(block.body.isUnknown)
  let (attributes, _) = block.body.attributesOnly().pair
  #expect(attributes["v"]?.expression.evaluate().value == .dynamic)
}
