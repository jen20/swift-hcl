// More tests of the JSON syntax. The expected values and diagnostics of
// the evaluation tests are those of Go HCL.

import Cty
import Foundation
import HCL
import TestSupport
import Testing

private let probeContext = HCLEvaluationContext(variables: [
  "u": .unknown(.string), "n": .null(.string), "l": .emptyList(of: .string),
])

private func range(_ startByte: Int, _ startColumn: Int, _ endByte: Int, _ endColumn: Int) -> String
{
  "p.json:1,\(startColumn),\(startByte)-1,\(endColumn),\(endByte)"
}

@Test(
  "Object keys and templates evaluate as in Go HCL",
  arguments: [
    (
      #"{"a${\"\"}":1,"a":2}"#, CtyValue.object(["a": .number(1)]),
      """
      Diagnostic error Duplicate object attribute
        Detail An attribute named "a" was already defined at p.json:1,2-12.
        Subject \(range(14, 15, 17, 18))
        Context nil
      """
    ),
    (
      #"{"${n}":1}"#, CtyValue.emptyObject,
      """
      Diagnostic error Invalid object key expression
        Detail Cannot use null value as an object key.
        Subject \(range(1, 2, 7, 8))
        Context nil
      """
    ),
    (
      #"{"${l}":1}"#, CtyValue.emptyObject,
      """
      Diagnostic error Invalid object key expression
        Detail Cannot use this expression as an object key: string required, but have list of string.
        Subject \(range(1, 2, 7, 8))
        Context nil
      """
    ),
    (
      #"{"${u}":1, "${n}":2}"#, CtyValue.dynamic,
      """
      Diagnostic error Invalid object key expression
        Detail Cannot use null value as an object key.
        Subject \(range(11, 12, 17, 18))
        Context nil
      """
    ),
    (
      #"["${", "x"]"#, CtyValue.tuple([.dynamic, .string("x")]),
      """
      Diagnostic error Missing expression
        Detail Expected the start of an expression, but found the end of the file.
        Subject \(range(4, 5, 4, 5))
        Context nil
      """
    ),
    (
      #"{"a": "${nope"}"#, CtyValue.object(["a": .dynamic]),
      """
      Diagnostic error Unclosed template interpolation sequence
        Detail There is no closing brace for this interpolation sequence before the end of the file. This might be caused by incorrect nesting inside the given expression.
        Subject \(range(7, 8, 9, 10))
        Context nil
      """
    ),
  ])
private func evaluationDiagnostics(_ source: String, _ want: CtyValue, _ diagnostics: String) {
  let (expression, parseDiagnostics) = HCLJSON.parseExpression(
    Array(source.utf8), filename: "p.json"
  ).pair
  #expect(parseDiagnostics.isEmpty)
  let (value, valueDiagnostics) = expression.evaluate(in: probeContext).pair
  #expect(value == want, "\(value.debugDescription)")
  #expect(dumpJSONDiagnostics(valueDiagnostics) == diagnostics)
}

@Test("The variables of object keys come before those of values, as in Go HCL")
func jsonKeyVariables() {
  let (expression, _) = HCLJSON.parseExpression(
    Array(#"{"${u}":1, "${n}":"${l}"}"#.utf8), filename: "p.json"
  ).pair
  let names = expression.variables.map { $0.rootName }
  #expect(names == ["u", "n", "l"])
  #expect(expression.variables.first?.sourceRange.description == "p.json:1,5-6")
}

@Test("The marks of object keys go on the object, as in the native syntax")
func jsonMarkedObjectKeys() {
  // Go HCL panics on a marked key in JSON. The native syntax
  // unmarks the key and puts its marks on the object.
  let (expression, _) = HCLJSON.parseExpression(
    Array(#"{"${k}": 1, "b": "${v}"}"#.utf8), filename: "p.json"
  ).pair
  let context = HCLEvaluationContext(variables: [
    "k": CtyValue.string("a").marked("key"),
    "v": CtyValue.string("x").marked("value"),
  ])
  let (value, diagnostics) = expression.evaluate(in: context).pair
  #expect(diagnostics.isEmpty)
  #expect(
    value
      == CtyValue.object(["a": .number(1), "b": CtyValue.string("x").marked("value")])
      .marked("key"))
}

@Test("Properties match a schema by their Unicode scalars, as in Go HCL")
func jsonContentMatchesNamesByScalars() {
  // In Go HCL, properties in NFD do not match schema names in NFC, though
  // Swift String == finds them equal.
  let schema = HCLBodySchema(
    attributes: [HCLAttributeSchema(name: "\u{E9}")],
    blocks: [HCLBlockHeaderSchema(type: "b\u{E9}")])
  let (file, _) = HCLJSON.parseConfiguration(
    Array("{\"e\u{301}\": 1, \"be\u{301}\": {}}".utf8), filename: "a.json"
  ).pair
  let (content, diagnostics) = file.body.content(matching: schema).pair
  #expect(content.attributes.isEmpty)
  #expect(content.blocks.isEmpty)
  #expect(
    diagnostics.map(\.summary) == [
      "Extraneous JSON object property", "Extraneous JSON object property",
    ])
}

@Test("Without an evaluation context, a string is its literal text")
func jsonLiteralStrings() {
  let (expression, _) = HCLJSON.parseExpression(
    Array(#"{"${a}": ["${b}"]}"#.utf8), filename: ""
  ).pair
  let (value, diagnostics) = expression.evaluate().pair
  #expect(diagnostics.isEmpty)
  #expect(value == .object(["${a}": .tuple([.string("${b}")])]))
}

@Test("The static analysis functions read JSON expressions")
func jsonStaticAnalysis() {
  func parse(_ source: String) -> any HCLExpression {
    HCLJSON.parseExpression(Array(source.utf8), filename: "").value
  }
  let (call, callDiagnostics) = result(try parse(#""foo(bar, 1)""#).requireStaticCall())
  #expect(!callDiagnostics.hasErrors)
  #expect(call?.name == "foo")
  #expect(call?.arguments.count == 2)
  #expect(parse("1").staticCall == nil)

  let (pairs, mapDiagnostics) = result(
    try parse(#"{"a": 1, "b": "c"}"#).requireStaticPairs())
  #expect(!mapDiagnostics.hasErrors)
  #expect(pairs?.map { $0.key.evaluate().value } == [.string("a"), .string("b")])
  #expect(pairs?.map { $0.value.evaluate().value } == [.number(1), .string("c")])
  #expect(pairs?.first?.key.range == rg(1, 1, 2, 4, 1, 5))
  #expect(parse("[]").staticPairs == nil)
  #expect(parse("{}").staticElements == nil)

  #expect(parse(#""foo""#).staticKeyword == "foo")
  #expect(parse("true").staticKeyword == nil)
  #expect(parse(#""1 + 1""#).staticTraversal == nil)
  #expect((try? parse(#""a.b""#).requireStaticRelativeTraversal())?.count == 2)
}

@Test("Only JSON expressions and bodies are JSON")
func jsonIsJSON() {
  let (file, _) = HCLJSON.parseConfiguration(Array(#"{"a": 1}"#.utf8), filename: "").pair
  #expect(file.body.isJSON)
  #expect(file.body.attributesOnly().value["a"]!.expression.isJSON)
  let (native, _) = HCLSyntax.parseConfiguration(Array("a = 1".utf8), filename: "").pair
  #expect(!native.body.isJSON)
  #expect(!native.body.attributesOnly().value["a"]!.expression.isJSON)
}

@Test("The diagnostic text writer names the JSON object at the subject")
func jsonDiagnosticContext() {
  let source = """
    {
      "resource": {
        "a": {"b": tru}
      }
    }
    """
  let (file, diagnostics) = HCLJSON.parseConfiguration(Array(source.utf8), filename: "test.json")
    .pair
  #expect(diagnostics.count == 1)
  let writer = HCLDiagnosticTextWriter(files: ["test.json": file])
  #expect(writer.text(for: [diagnostics[0]]).contains(", in resource.a:"))
}

// MARK: Deep nesting

private let depth = 100_000

@Test("Arrays nested 100,000 deep parse, evaluate and navigate")
func jsonDeepArrays() {
  let source = String(repeating: "[", count: depth) + String(repeating: "]", count: depth)
  let (file, diagnostics) = HCLJSON.parseConfiguration(Array(source.utf8), filename: "").pair
  #expect(diagnostics.isEmpty)
  #expect(
    file.body.contextDescription(at: depth) == String(repeating: "[0]", count: depth - 1))

  let (expression, _) = HCLJSON.parseExpression(Array(source.utf8), filename: "").pair
  #expect(expression.variables.isEmpty)
  var (value, valueDiagnostics) = expression.evaluate(in: HCLEvaluationContext()).pair
  #expect(valueDiagnostics.isEmpty)
  var levels = 1
  while let element = value.elements.first(where: { _ in true }) {
    value = element.value
    levels += 1
  }
  #expect(levels == depth)
}

@Test("Objects nested 100,000 deep evaluate, with their variables")
func jsonDeepObjects() {
  let source =
    String(repeating: #"{"a":"#, count: depth) + #""${x}""# + String(repeating: "}", count: depth)
  let (expression, diagnostics) = HCLJSON.parseExpression(Array(source.utf8), filename: "").pair
  #expect(diagnostics.isEmpty)
  #expect(expression.variables.map(\.rootName) == ["x"])
  let (value, valueDiagnostics) = expression.evaluate(
    in: HCLEvaluationContext(variables: ["x": .true])
  ).pair
  #expect(valueDiagnostics.isEmpty)
  var inner = value
  var levels = 0
  while inner.type.isObjectType {
    inner = inner.attribute(named: "a")
    levels += 1
  }
  #expect(levels == depth)
  #expect(inner == .true)
}

@Test("Unclosed arrays and objects 100,000 deep give a diagnostic for each")
func jsonDeepUnclosed() {
  let arrays = String(repeating: "[", count: depth)
  let (_, arrayDiagnostics) = HCLJSON.parseExpression(Array(arrays.utf8), filename: "").pair
  // "Missing value", then "Unclosed object" for each array, as in Go HCL.
  #expect(arrayDiagnostics.count == depth + 1)
  #expect(arrayDiagnostics.first?.summary == "Missing value")
  #expect(arrayDiagnostics.last?.summary == "Unclosed object")

  // Each object is the name of the property of the one around it.
  let objects = String(repeating: "{", count: depth)
  let (file, objectDiagnostics) = HCLJSON.parseConfiguration(Array(objects.utf8), filename: "").pair
  #expect(objectDiagnostics.count == depth + 2)
  #expect(objectDiagnostics.first?.summary == "Missing value")
  #expect(objectDiagnostics.last?.summary == "Root value must be object")
  #expect(file.body.attributesOnly().value.isEmpty)
}

@Test("A diagnostic does not show a marked object key")
func duplicateMarkedKey() {
  let context = HCLEvaluationContext(variables: [
    "k": CtyValue.string("s3cret").marked("sensitive"), "p": .string("s3cret"),
  ])
  for source in [#"{"${k}":1,"${k}":2}"#, #"{"${k}":1,"${p}":2}"#, #"{"${p}":1,"${k}":2}"#] {
    let (expression, _) = HCLJSON.parseExpression(Array(source.utf8), filename: "p.json").pair
    let (value, diagnostics) = expression.evaluate(in: context).pair
    #expect(value == CtyValue.object(["s3cret": .number(1)]).marked("sensitive"))
    #expect(
      diagnostics.map(\.detail) == [
        "An attribute with the same name was already defined at p.json:1,2-8."
      ])
    let text = HCLDiagnosticTextWriter(files: [:]).text(for: diagnostics)
    #expect(!text.contains("s3cret"), "\(text)")
  }
}

@Test("An unknown object key keeps the marks of the other keys")
func unknownKeyKeepsMarks() {
  let context = HCLEvaluationContext(variables: [
    "k": CtyValue.string("a").marked("sensitive"), "u": .unknown(.string),
    "m": CtyValue.unknown(.string).marked("sensitive"),
  ])
  for source in [#"{"${k}":1,"${u}":2}"#, #"{"${u}":1,"${k}":2}"#, #"{"${m}":1}"#] {
    let (expression, _) = HCLJSON.parseExpression(Array(source.utf8), filename: "p.json").pair
    let (value, diagnostics) = expression.evaluate(in: context).pair
    #expect(value == CtyValue.dynamic.marked("sensitive"))
    #expect(diagnostics.isEmpty)
  }
}

// U+0600 joins with the character after it in one grapheme cluster.
@Test("A quote or a backslash ends the grapheme cluster before it")
func quoteAfterAPrependedMark() {
  for (source, want, column) in [
    ("[\"\u{600}\",\"b\"]", ["\u{600}", "b"], 10),
    ("[\"\u{600}\\\"\",\"b\"]", ["\u{600}\"", "b"], 12),
  ] {
    let (expression, diagnostics) = HCLJSON.parseExpression(
      Array(source.utf8), filename: "p.json"
    ).pair
    #expect(diagnostics.isEmpty)
    #expect(expression.evaluate(in: nil).value == .tuple(want.map { .string($0) }))
    #expect(expression.range.end.column == column)
  }
}
