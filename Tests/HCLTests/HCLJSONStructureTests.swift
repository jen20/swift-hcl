// The tests compare the content and the diagnostics.

import Cty
import HCL
import TestSupport
import Testing

struct JSONContentCase: Sendable, CustomTestStringConvertible {
  var id: String
  var source: String
  var schema: HCLBodySchema
  var content: String
  var diagnostics: String

  init(_ id: String, _ source: String, schema: HCLBodySchema, content: String, diagnostics: String)
  {
    self.id = id
    self.source = source
    self.schema = schema
    self.content = content
    self.diagnostics = diagnostics
  }

  var testDescription: String { id }
}

struct JSONAttributesCase: Sendable, CustomTestStringConvertible {
  var id: String
  var source: String
  var attributes: String
  var diagnostics: String

  init(_ id: String, _ source: String, attributes: String, diagnostics: String) {
    self.id = id
    self.source = source
    self.attributes = attributes
    self.diagnostics = diagnostics
  }

  var testDescription: String { id }
}

private let partialContentCases: [JSONContentCase] = [
  JSONContentCase(
    "TestBodyPartialContent/00-{}", "{}",
    schema: HCLBodySchema(
      attributes: [],
      blocks: []),
    content: #"""
      Attributes
      Blocks
      MissingItemRange test.json:1,2,1-1,3,2
      """#,
    diagnostics: #"""
      """#),
  JSONContentCase(
    "TestBodyPartialContent/01-[]", "[]",
    schema: HCLBodySchema(
      attributes: [],
      blocks: []),
    content: #"""
      Attributes
      Blocks
      MissingItemRange test.json:1,1,0-1,2,1
      """#,
    diagnostics: #"""
      """#),
  JSONContentCase(
    "TestBodyPartialContent/02-[{}]", "[{}]",
    schema: HCLBodySchema(
      attributes: [],
      blocks: []),
    content: #"""
      Attributes
      Blocks
      MissingItemRange test.json:1,1,0-1,2,1
      """#,
    diagnostics: #"""
      """#),
  JSONContentCase(
    "TestBodyPartialContent/03-[[]]", "[[]]",
    schema: HCLBodySchema(
      attributes: [],
      blocks: []),
    content: #"""
      Attributes
      Blocks
      MissingItemRange test.json:1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Incorrect JSON value type
        Detail A JSON object is required here, to define arguments and child blocks.
        Subject test.json:1,2,1-1,3,2
        Context nil
      """#),
  JSONContentCase(
    "TestBodyPartialContent/04-{\"//\":_\"comment_that_should_be_ignored\"}",
    "{\"//\": \"comment that should be ignored\"}",
    schema: HCLBodySchema(
      attributes: [],
      blocks: []),
    content: #"""
      Attributes
      Blocks
      MissingItemRange test.json:1,40,39-1,41,40
      """#,
    diagnostics: #"""
      """#),
  JSONContentCase(
    "TestBodyPartialContent/05-{\"//\":_\"comment_that_should_be_ignored\",_\"//\":_\"another_comment\"}",
    "{\"//\": \"comment that should be ignored\", \"//\": \"another comment\"}",
    schema: HCLBodySchema(
      attributes: [],
      blocks: []),
    content: #"""
      Attributes
      Blocks
      MissingItemRange test.json:1,65,64-1,66,65
      """#,
    diagnostics: #"""
      """#),
  JSONContentCase(
    "TestBodyPartialContent/06-{\"name\":\"Ermintrude\"}", "{\"name\":\"Ermintrude\"}",
    schema: HCLBodySchema(
      attributes: [HCLAttributeSchema(name: "name", isRequired: false)],
      blocks: []),
    content: #"""
      Attributes
        Attribute name name=name
          Range test.json:1,2,1-1,21,20
          NameRange test.json:1,2,1-1,8,7
          Expression
            String "Ermintrude" test.json:1,9,8-1,21,20
      Blocks
      MissingItemRange test.json:1,21,20-1,22,21
      """#,
    diagnostics: #"""
      """#),
  JSONContentCase(
    "TestBodyPartialContent/07-[{\"name\":\"Ermintrude\"}]", "[{\"name\":\"Ermintrude\"}]",
    schema: HCLBodySchema(
      attributes: [HCLAttributeSchema(name: "name", isRequired: false)],
      blocks: []),
    content: #"""
      Attributes
        Attribute name name=name
          Range test.json:1,3,2-1,22,21
          NameRange test.json:1,3,2-1,9,8
          Expression
            String "Ermintrude" test.json:1,10,9-1,22,21
      Blocks
      MissingItemRange test.json:1,1,0-1,2,1
      """#,
    diagnostics: #"""
      """#),
  JSONContentCase(
    "TestBodyPartialContent/08-{\"name\":\"Ermintrude\"}", "{\"name\":\"Ermintrude\"}",
    schema: HCLBodySchema(
      attributes: [
        HCLAttributeSchema(name: "name", isRequired: true),
        HCLAttributeSchema(name: "age", isRequired: true),
      ],
      blocks: []),
    content: #"""
      Attributes
        Attribute name name=name
          Range test.json:1,2,1-1,21,20
          NameRange test.json:1,2,1-1,8,7
          Expression
            String "Ermintrude" test.json:1,9,8-1,21,20
      Blocks
      MissingItemRange test.json:1,21,20-1,22,21
      """#,
    diagnostics: #"""
      Diagnostic error Missing required argument
        Detail The argument "age" is required, but no definition was found.
        Subject test.json:1,21,20-1,22,21
        Context nil
      """#),
  JSONContentCase(
    "TestBodyPartialContent/09-{\"resource\":_null}", "{\"resource\": null}",
    schema: HCLBodySchema(
      attributes: [],
      blocks: [HCLBlockHeaderSchema(type: "resource", labelNames: [])]),
    content: #"""
      Attributes
      Blocks
      MissingItemRange test.json:1,18,17-1,19,18
      """#,
    diagnostics: #"""
      """#),
  JSONContentCase(
    "TestBodyPartialContent/10-{\"resource\":_{_\"nested\":_null_}}",
    "{\"resource\": { \"nested\": null }}",
    schema: HCLBodySchema(
      attributes: [],
      blocks: [HCLBlockHeaderSchema(type: "resource", labelNames: ["name"])]),
    content: #"""
      Attributes
      Blocks
      MissingItemRange test.json:1,32,31-1,33,32
      """#,
    diagnostics: #"""
      """#),
  JSONContentCase(
    "TestBodyPartialContent/11-{\"resource\":{}}", "{\"resource\":{}}",
    schema: HCLBodySchema(
      attributes: [],
      blocks: [HCLBlockHeaderSchema(type: "resource", labelNames: [])]),
    content: #"""
      Attributes
      Blocks
        Block resource []
          DefRange test.json:1,13,12-1,14,13
          TypeRange test.json:1,2,1-1,12,11
          LabelRanges []
          Body hidden=[]
            Object test.json:1,13,12-1,15,14 open=test.json:1,13,12-1,14,13 close=test.json:1,14,13-1,15,14
      MissingItemRange test.json:1,15,14-1,16,15
      """#,
    diagnostics: #"""
      """#),
  JSONContentCase(
    "TestBodyPartialContent/12-{\"resource\":[{},{}]}", "{\"resource\":[{},{}]}",
    schema: HCLBodySchema(
      attributes: [],
      blocks: [HCLBlockHeaderSchema(type: "resource", labelNames: [])]),
    content: #"""
      Attributes
      Blocks
        Block resource []
          DefRange test.json:1,13,12-1,14,13
          TypeRange test.json:1,2,1-1,12,11
          LabelRanges []
          Body hidden=[]
            Object test.json:1,14,13-1,16,15 open=test.json:1,14,13-1,15,14 close=test.json:1,15,14-1,16,15
        Block resource []
          DefRange test.json:1,13,12-1,14,13
          TypeRange test.json:1,2,1-1,12,11
          LabelRanges []
          Body hidden=[]
            Object test.json:1,17,16-1,19,18 open=test.json:1,17,16-1,18,17 close=test.json:1,18,17-1,19,18
      MissingItemRange test.json:1,20,19-1,21,20
      """#,
    diagnostics: #"""
      """#),
  JSONContentCase(
    "TestBodyPartialContent/13-{\"resource\":{\"foo_instance\":{\"bar\":{}}}}",
    "{\"resource\":{\"foo_instance\":{\"bar\":{}}}}",
    schema: HCLBodySchema(
      attributes: [],
      blocks: [HCLBlockHeaderSchema(type: "resource", labelNames: ["type", "name"])]),
    content: #"""
      Attributes
      Blocks
        Block resource ["foo_instance" "bar"]
          DefRange test.json:1,36,35-1,37,36
          TypeRange test.json:1,2,1-1,12,11
          LabelRanges [test.json:1,14,13-1,28,27, test.json:1,30,29-1,35,34]
          Body hidden=[]
            Object test.json:1,36,35-1,38,37 open=test.json:1,36,35-1,37,36 close=test.json:1,37,36-1,38,37
      MissingItemRange test.json:1,40,39-1,41,40
      """#,
    diagnostics: #"""
      """#),
  JSONContentCase(
    "TestBodyPartialContent/14-{\"resource\":{\"foo_instance\":[{\"bar\":{}},_{\"bar\":{}}]}}",
    "{\"resource\":{\"foo_instance\":[{\"bar\":{}}, {\"bar\":{}}]}}",
    schema: HCLBodySchema(
      attributes: [],
      blocks: [HCLBlockHeaderSchema(type: "resource", labelNames: ["type", "name"])]),
    content: #"""
      Attributes
      Blocks
        Block resource ["foo_instance" "bar"]
          DefRange test.json:1,37,36-1,38,37
          TypeRange test.json:1,2,1-1,12,11
          LabelRanges [test.json:1,14,13-1,28,27, test.json:1,31,30-1,36,35]
          Body hidden=[]
            Object test.json:1,37,36-1,39,38 open=test.json:1,37,36-1,38,37 close=test.json:1,38,37-1,39,38
        Block resource ["foo_instance" "bar"]
          DefRange test.json:1,49,48-1,50,49
          TypeRange test.json:1,2,1-1,12,11
          LabelRanges [test.json:1,14,13-1,28,27, test.json:1,43,42-1,48,47]
          Body hidden=[]
            Object test.json:1,49,48-1,51,50 open=test.json:1,49,48-1,50,49 close=test.json:1,50,49-1,51,50
      MissingItemRange test.json:1,54,53-1,55,54
      """#,
    diagnostics: #"""
      """#),
  JSONContentCase(
    "TestBodyPartialContent/15-{\"name\":\"Ermintrude\"}", "{\"name\":\"Ermintrude\"}",
    schema: HCLBodySchema(
      attributes: [],
      blocks: [HCLBlockHeaderSchema(type: "name", labelNames: [])]),
    content: #"""
      Attributes
      Blocks
      MissingItemRange test.json:1,21,20-1,22,21
      """#,
    diagnostics: #"""
      Diagnostic error Incorrect JSON value type
        Detail Either a JSON object or a JSON array is required, representing the contents of one or more "name" blocks.
        Subject test.json:1,9,8-1,21,20
        Context nil
      """#),
  JSONContentCase(
    "TestBodyPartialContent/16-[{\"name\":\"Ermintrude\"},{\"name\":\"Ermintrude\"}]",
    "[{\"name\":\"Ermintrude\"},{\"name\":\"Ermintrude\"}]",
    schema: HCLBodySchema(
      attributes: [HCLAttributeSchema(name: "name", isRequired: false)],
      blocks: []),
    content: #"""
      Attributes
        Attribute name name=name
          Range test.json:1,3,2-1,22,21
          NameRange test.json:1,3,2-1,9,8
          Expression
            String "Ermintrude" test.json:1,10,9-1,22,21
      Blocks
      MissingItemRange test.json:1,1,0-1,2,1
      """#,
    diagnostics: #"""
      Diagnostic error Duplicate argument
        Detail The argument "name" was already set at test.json:1,3-22.
        Subject test.json:1,25,24-1,31,30
        Context test.json:1,25,24-1,31,30
      """#),
]

private let contentCases: [JSONContentCase] = [
  JSONContentCase(
    "TestBodyContent/00-{\"unknown\":_true}", "{\"unknown\": true}",
    schema: HCLBodySchema(
      attributes: [],
      blocks: []),
    content: #"""
      Attributes
      Blocks
      MissingItemRange test.json:1,17,16-1,18,17
      """#,
    diagnostics: #"""
      Diagnostic error Extraneous JSON object property
        Detail No argument or block type is named "unknown".
        Subject test.json:1,2,1-1,11,10
        Context test.json:1,2,1-1,11,10
      """#),
  JSONContentCase(
    "TestBodyContent/01-{\"//\":_\"comment_that_should_be_ignored\"}",
    "{\"//\": \"comment that should be ignored\"}",
    schema: HCLBodySchema(
      attributes: [],
      blocks: []),
    content: #"""
      Attributes
      Blocks
      MissingItemRange test.json:1,40,39-1,41,40
      """#,
    diagnostics: #"""
      """#),
  JSONContentCase(
    "TestBodyContent/02-{\"unknow\":_true}", "{\"unknow\": true}",
    schema: HCLBodySchema(
      attributes: [HCLAttributeSchema(name: "unknown", isRequired: false)],
      blocks: []),
    content: #"""
      Attributes
      Blocks
      MissingItemRange test.json:1,16,15-1,17,16
      """#,
    diagnostics: #"""
      Diagnostic error Extraneous JSON object property
        Detail No argument or block type is named "unknow". Did you mean "unknown"?
        Subject test.json:1,2,1-1,10,9
        Context test.json:1,2,1-1,10,9
      """#),
  JSONContentCase(
    "TestBodyContent/03-{\"unknow\":_true,_\"unnown\":_true}",
    "{\"unknow\": true, \"unnown\": true}",
    schema: HCLBodySchema(
      attributes: [HCLAttributeSchema(name: "unknown", isRequired: false)],
      blocks: []),
    content: #"""
      Attributes
      Blocks
      MissingItemRange test.json:1,32,31-1,33,32
      """#,
    diagnostics: #"""
      Diagnostic error Extraneous JSON object property
        Detail No argument or block type is named "unknow". Did you mean "unknown"?
        Subject test.json:1,2,1-1,10,9
        Context test.json:1,2,1-1,10,9
      Diagnostic error Extraneous JSON object property
        Detail No argument or block type is named "unnown". Did you mean "unknown"?
        Subject test.json:1,18,17-1,26,25
        Context test.json:1,18,17-1,26,25
      """#),
]

private let justAttributesCases: [JSONAttributesCase] = [
  JSONAttributesCase(
    "TestJustAttributes/00-{}", "{}",
    attributes: #"""
      Attributes
      """#,
    diagnostics: #"""
      """#),
  JSONAttributesCase(
    "TestJustAttributes/01-{\"foo\":_true}", "{\"foo\": true}",
    attributes: #"""
      Attributes
        Attribute foo name=foo
          Range test.json:1,2,1-1,13,12
          NameRange test.json:1,2,1-1,7,6
          Expression
            Bool true test.json:1,9,8-1,13,12
      """#,
    diagnostics: #"""
      """#),
  JSONAttributesCase(
    "TestJustAttributes/02-{\"//\":_\"comment_that_should_be_ignored\"}",
    "{\"//\": \"comment that should be ignored\"}",
    attributes: #"""
      Attributes
      """#,
    diagnostics: #"""
      """#),
  JSONAttributesCase(
    "TestJustAttributes/03-{\"foo\":_true,_\"foo\":_true}", "{\"foo\": true, \"foo\": true}",
    attributes: #"""
      Attributes
        Attribute foo name=foo
          Range test.json:1,2,1-1,13,12
          NameRange test.json:1,2,1-1,7,6
          Expression
            Bool true test.json:1,9,8-1,13,12
      """#,
    diagnostics: #"""
      Diagnostic error Duplicate attribute definition
        Detail The argument "foo" was already set at test.json:1,2-13.
        Subject test.json:1,15,14-1,20,19
        Context nil
      """#),
]

private func parseFile(_ source: String) -> HCLFile {
  let (file, diagnostics) = HCLJSON.parseConfiguration(Array(source.utf8), filename: "test.json")
    .pair
  #expect(diagnostics.isEmpty, "\(diagnostics)")
  return file
}

@Test("TestBodyPartialContent", arguments: partialContentCases)
private func bodyPartialContent(_ test: JSONContentCase) {
  let (partial, diagnostics) = parseFile(test.source).body.partialContent(matching: test.schema)
    .pair
  let content = partial.content
  #expect(dumpJSONContent(content) == test.content)
  #expect(dumpJSONDiagnostics(diagnostics) == test.diagnostics)
}

@Test("TestBodyContent", arguments: contentCases)
private func bodyContent(_ test: JSONContentCase) {
  let (content, diagnostics) = parseFile(test.source).body.content(matching: test.schema).pair
  #expect(dumpJSONContent(content) == test.content)
  #expect(dumpJSONDiagnostics(diagnostics) == test.diagnostics)
}

@Test("TestJustAttributes", arguments: justAttributesCases)
private func attributesOnly(_ test: JSONAttributesCase) {
  let (attributes, diagnostics) = parseFile(test.source).body.attributesOnly().pair
  #expect(dumpJSONAttributes(attributes) == test.attributes)
  #expect(dumpJSONDiagnostics(diagnostics) == test.diagnostics)
}

private func root(_ name: String, _ range: HCLRange) -> HCLTraversal {
  HCLTraversal(name, range: range)
}

@Test(
  "TestExpressionVariables",
  arguments: [
    (#"{"a":true}"#, []),
    (#"{"a":"${foo}"}"#, [root("foo", rg(8, 1, 9, 11, 1, 12, file: "test.json"))]),
    (#"{"a":["${foo}"]}"#, [root("foo", rg(9, 1, 10, 12, 1, 13, file: "test.json"))]),
    (#"{"a":{"b":"${foo}"}}"#, [root("foo", rg(13, 1, 14, 16, 1, 17, file: "test.json"))]),
    (#"{"a":{"${foo}":"b"}}"#, [root("foo", rg(9, 1, 10, 12, 1, 13, file: "test.json"))]),
  ] as [(String, [HCLTraversal])])
private func expressionVariables(_ source: String, _ want: [HCLTraversal]) {
  let (attributes, diagnostics) = parseFile(source).body.attributesOnly().pair
  #expect(diagnostics.isEmpty)
  #expect(attributes["a"]?.expression.variables == want)
}

// The test parses a string to make the expression.
@Test("TestExpressionAsTraversal")
private func jsonExpressionAsTraversal() {
  let (expression, _) = HCLJSON.parseExpression(Array(#""foo.bar[0]""#.utf8), filename: "").pair
  let (traversal, diagnostics) = result(try expression.requireStaticTraversal())
  #expect(!diagnostics.hasErrors)
  #expect(traversal?.path.count == 2)
}

@Test("TestExpressionAsTraversalPattern")
private func jsonExpressionAsTraversalPattern() {
  let (expression, _) = HCLJSON.parseExpression(
    Array(#""foo.bar[*]""#.utf8), filename: "test.hcl.json"
  ).pair
  let (got, diagnostics) = result(try expression.requireStaticTraversalPattern())
  #expect(!diagnostics.hasErrors)
  let want: HCLTraversal = HCLTraversal(
    "foo", range: rg(0, 1, 1, 3, 1, 4, file: "test.hcl.json"),
    path: [
      .attribute("bar", range: rg(3, 1, 4, 7, 1, 8, file: "test.hcl.json")),
      .splat(range: rg(7, 1, 8, 10, 1, 11, file: "test.hcl.json")),
    ])
  #expect(got == want)
}

@Test("TestStaticExpressionList")
private func jsonStaticExpressionList() {
  let (expression, _) = HCLJSON.parseExpression(Array(#"["hello"]"#.utf8), filename: "").pair
  let (expressions, diagnostics) = result(try expression.requireStaticElements())
  #expect(!diagnostics.hasErrors)
  #expect(expressions?.count == 1)
  #expect(expressions?.first?.range == rg(1, 1, 2, 8, 1, 9))
  #expect(expressions?.first?.evaluate().value == .string("hello"))
}

@Test("TestExpression_Value")
private func jsonExpressionValue() {
  let source = """
    {
      "string": "string_val",
      "number": 5,
      "bool_true": true,
      "bool_false": false,
      "array": ["a"],
      "object": {"key": "value"},
      "null": null
    }
    """
  let expected: [String: CtyValue] = [
    "string": .string("string_val"),
    "number": .number(5),
    "bool_true": .bool(true),
    "bool_false": .bool(false),
    "array": .tuple([.string("a")]),
    "object": .object(["key": .string("value")]),
    "null": .null(.dynamic),
  ]
  let (file, parseDiagnostics) = HCLJSON.parseConfiguration(Array(source.utf8), filename: "").pair
  #expect(parseDiagnostics.isEmpty)
  let (attributes, diagnostics) = file.body.attributesOnly().pair
  #expect(diagnostics.isEmpty)
  for (name, want) in expected {
    let (value, valueDiagnostics) = attributes[name]!.expression.evaluate(
      in: HCLEvaluationContext()
    ).pair
    #expect(valueDiagnostics.isEmpty)
    #expect(value == want, "\(name)")
  }
}

@Test(
  "TestExpressionValue_Diags",
  arguments: [
    ("string: happy", #"{"v": "happy ${VAR1}"}"#, CtyValue.string("happy case"), ""),
    (
      "string: unhappy", #"{"v": "happy ${UNKNOWN}"}"#,
      CtyValue.unknown(.string).refinedAsNotNull(),
      "Unknown variable"
    ),
    (
      "object_val: happy", #"{"v": {"key": "happy ${VAR1}"}}"#,
      CtyValue.object(["key": .string("happy case")]), ""
    ),
    (
      "object_val: unhappy", #"{"v": {"key": "happy ${UNKNOWN}"}}"#,
      CtyValue.object(["key": .unknown(.string).refinedAsNotNull()]), "Unknown variable"
    ),
    (
      "object_key: happy", #"{"v": {"happy ${VAR1}": "val"}}"#,
      CtyValue.object(["happy case": .string("val")]), ""
    ),
    (
      "object_key: unhappy", #"{"v": {"happy ${UNKNOWN}": "val"}}"#, CtyValue.dynamic,
      "Unknown variable"
    ),
    ("array: happy", #"{"v": ["happy ${VAR1}"]}"#, CtyValue.tuple([.string("happy case")]), ""),
    (
      "array: unhappy", #"{"v": ["happy ${UNKNOWN}"]}"#,
      CtyValue.tuple([.unknown(.string).refinedAsNotNull()]), "Unknown variable"
    ),
  ])
private func expressionValueDiagnostics(
  _ name: String, _ source: String, _ expected: CtyValue, _ error: String
) {
  let (file, parseDiagnostics) = HCLJSON.parseConfiguration(Array(source.utf8), filename: "").pair
  #expect(parseDiagnostics.isEmpty)
  let (attributes, diagnostics) = file.body.attributesOnly().pair
  #expect(diagnostics.isEmpty)
  let context = HCLEvaluationContext(variables: ["VAR1": .string("case")])
  let (value, valueDiagnostics) = attributes["v"]!.expression.evaluate(in: context).pair
  if error.isEmpty {
    #expect(valueDiagnostics.isEmpty)
  } else {
    #expect(valueDiagnostics.first?.description.contains(error) == true)
  }
  #expect(value == expected, "\(value.debugDescription)")
}
