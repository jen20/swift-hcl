// Each case has its body as JSON, which the test parses with the JSON
// syntax. The case IDs are the JSON, with a #NN suffix for a repeated
// text. Each case also has the same body in the native syntax, which the
// test decodes too. With the native syntax, Go HCL gives the same
// diagnostic counts and results for every case, with the ranges of the
// native source in the last case.

import Cty
import HCL
import Testing

private struct Empty: HCLDecodable, Equatable {
  static var hclFields: [HCLField<Self>] { [] }
  init() {}
  init(from fields: HCLDecodedFields<Self>) {}
}

private struct WithNameExpression: HCLDecodable {
  let name: (any HCLExpression)?
  static var hclFields: [HCLField<Self>] { [.attribute("name", \.name)] }
  init(from fields: HCLDecodedFields<Self>) { name = fields[\.name] }
}

private struct WithTwoAttributes: HCLDecodable, Equatable {
  let a: String
  let b: String
  static var hclFields: [HCLField<Self>] {
    [.attribute("a", \.a, default: ""), .attribute("b", \.b, default: "")]
  }
  init(from fields: HCLDecodedFields<Self>) {
    a = fields[\.a]
    b = fields[\.b]
  }
}

private struct WithListOfNestedBlocks: HCLDecodable {
  let nested: [WithTwoAttributes]
  static var hclFields: [HCLField<Self>] { [.block("nested", \.nested)] }
  init(from fields: HCLDecodedFields<Self>) { nested = fields[\.nested] }
}

private struct RequiredName: HCLDecodable, Equatable {
  let name: String
  static var hclFields: [HCLField<Self>] { [.attribute("name", \.name)] }
  init(from fields: HCLDecodedFields<Self>) { name = fields[\.name] }
}

private struct PointerName: HCLDecodable, Equatable {
  let name: String?
  static var hclFields: [HCLField<Self>] { [.attribute("name", \.name)] }
  init(from fields: HCLDecodedFields<Self>) { name = fields[\.name] }
}

private struct OptionalName: HCLDecodable, Equatable {
  let name: String
  static var hclFields: [HCLField<Self>] { [.attribute("name", \.name, default: "")] }
  init(from fields: HCLDecodedFields<Self>) { name = fields[\.name] }
}

private struct NameAndRemainingAttributes: HCLDecodable {
  let name: String
  let attributes: [String: HCLAttribute]
  static var hclFields: [HCLField<Self>] {
    [.attribute("name", \.name), .remainingBody(\.attributes)]
  }
  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
    attributes = fields[\.attributes]
  }
}

private struct NameAndRemainingBody: HCLDecodable {
  let name: String
  let remain: (any HCLBody)?
  static var hclFields: [HCLField<Self>] { [.attribute("name", \.name), .remainingBody(\.remain)] }
  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
    remain = fields[\.remain]
  }
}

private struct NameAndRemainingValues: HCLDecodable, Equatable {
  let name: String
  let remain: [String: CtyValue]
  static var hclFields: [HCLField<Self>] { [.attribute("name", \.name), .remainingBody(\.remain)] }
}

extension NameAndRemainingValues {
  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
    remain = fields[\.remain]
  }
}

private struct NameBodyAndRemain: HCLDecodable {
  let name: String
  let body: (any HCLBody)?
  let remain: (any HCLBody)?
  static var hclFields: [HCLField<Self>] {
    [.attribute("name", \.name), .body(\.body), .remainingBody(\.remain)]
  }
  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
    body = fields[\.body]
    remain = fields[\.remain]
  }
}

private struct RequiredNoodle: HCLDecodable {
  let noodle: Empty
  static var hclFields: [HCLField<Self>] { [.block("noodle", \.noodle)] }
  init(from fields: HCLDecodedFields<Self>) { noodle = fields[\.noodle] }
}

private struct PointerNoodle: HCLDecodable {
  let noodle: Empty?
  static var hclFields: [HCLField<Self>] { [.block("noodle", \.noodle)] }
  init(from fields: HCLDecodedFields<Self>) { noodle = fields[\.noodle] }
}

private struct NoodleList: HCLDecodable {
  let noodle: [Empty]
  static var hclFields: [HCLField<Self>] { [.block("noodle", \.noodle)] }
  init(from fields: HCLDecodedFields<Self>) { noodle = fields[\.noodle] }
}

private struct NamedNoodle: HCLDecodable {
  let name: String
  static var hclFields: [HCLField<Self>] { [.label("name", \.name)] }
  init(from fields: HCLDecodedFields<Self>) { name = fields[\.name] }
}

private struct LabelledNoodle: HCLDecodable {
  let noodle: NamedNoodle
  static var hclFields: [HCLField<Self>] { [.block("noodle", \.noodle)] }
  init(from fields: HCLDecodedFields<Self>) { noodle = fields[\.noodle] }
}

private struct LabelledNoodles: HCLDecodable {
  let noodles: [NamedNoodle]
  static var hclFields: [HCLField<Self>] { [.block("noodle", \.noodles)] }
  init(from fields: HCLDecodedFields<Self>) { noodles = fields[\.noodles] }
}

private struct NamedTypedNoodle: HCLDecodable {
  let name: String
  let type: String
  static var hclFields: [HCLField<Self>] { [.label("name", \.name), .attribute("type", \.type)] }
  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
    type = fields[\.type]
  }
}

private struct TypedNoodle: HCLDecodable {
  let noodle: NamedTypedNoodle
  static var hclFields: [HCLField<Self>] { [.block("noodle", \.noodle)] }
  init(from fields: HCLDecodedFields<Self>) { noodle = fields[\.noodle] }
}

private struct FooRanges: Equatable {
  let type: String
  let typeLabelRange: HCLRange
  let name: String
  let nameLabelRange: HCLRange

  let definitionRange: HCLRange
  let typeRange: HCLRange

  let attribute: String
  let attributeRange: HCLRange
  let attributeNameRange: HCLRange
  let attributeValueRange: HCLRange
}

extension FooRanges: HCLDecodable {
  static var hclFields: [HCLField<Self>] {
    [
      .label("type", \.type),
      .labelRange("type", \.typeLabelRange),
      .label("name", \.name),
      .labelRange("name", \.nameLabelRange),
      .definitionRange(\.definitionRange),
      .typeRange(\.typeRange),
      .attribute("value", \.attribute),
      .attributeRange("value", \.attributeRange),
      .attributeNameRange("value", \.attributeNameRange),
      .attributeValueRange("value", \.attributeValueRange),
    ]
  }

  init(from fields: HCLDecodedFields<Self>) {
    type = fields[\.type]
    typeLabelRange = fields[\.typeLabelRange]
    name = fields[\.name]
    nameLabelRange = fields[\.nameLabelRange]
    definitionRange = fields[\.definitionRange]
    typeRange = fields[\.typeRange]
    attribute = fields[\.attribute]
    attributeRange = fields[\.attributeRange]
    attributeNameRange = fields[\.attributeNameRange]
    attributeValueRange = fields[\.attributeValueRange]
  }
}

private struct WithFooRanges: Equatable {
  let foo: FooRanges
}

extension WithFooRanges: HCLDecodable {
  static var hclFields: [HCLField<Self>] { [.block("foo", \.foo)] }
  init(from fields: HCLDecodedFields<Self>) { foo = fields[\.foo] }
}

/// A range on line 1 of the file.
private func makeRange(_ filename: String, _ start: Int, _ end: Int) -> HCLRange {
  HCLRange(
    filename: filename, start: HCLPosition(line: 1, column: start, byte: start - 1),
    end: HCLPosition(line: 1, column: end, byte: end - 1))
}

/// One case: decodes the body and gives the diagnostics and whether the
/// result is right.
private struct DecodeBodyCase: Sendable {
  var id: String
  var native: String
  var diagnosticCount: Int
  /// Decodes the body of the file with the name.
  var run: @Sendable (any HCLBody, String) -> (diagnostics: HCLDiagnostics, ok: Bool)
}

/// A case that decodes into a new value, with a check of the value that
/// depends on the name of the file. The value must be `nil` if and only if
/// the diagnostics have errors, and the check runs only on a value.
private func decodingInFile<T: HCLDecodable & SendableMetatype>(
  _ id: String, _ native: String, _ type: T.Type, _ diagnosticCount: Int,
  check: @escaping @Sendable (T, String) -> Bool
) -> DecodeBodyCase {
  DecodeBodyCase(id: id, native: native, diagnosticCount: diagnosticCount) { body, filename in
    let (value, diagnostics) = HCLDecoder().decode(T.self, from: body).pair
    guard let value else { return (diagnostics, diagnostics.hasErrors) }
    return (diagnostics, !diagnostics.hasErrors && check(value, filename))
  }
}

/// A case that decodes into a new value.
private func decoding<T: HCLDecodable & SendableMetatype>(
  _ id: String, _ native: String, _ type: T.Type, _ diagnosticCount: Int,
  check: @escaping @Sendable (T) -> Bool = { _ in true }
) -> DecodeBodyCase {
  decodingInFile(id, native, type, diagnosticCount) { value, _ in check(value) }
}

/// A case that decodes into a dictionary.
private func decodingMap<V>(
  _ id: String, _ native: String, _ diagnosticCount: Int,
  decode: @escaping @Sendable (any HCLBody) -> HCLResult<[String: V]?>,
  check: @escaping @Sendable ([String: V]) -> Bool
) -> DecodeBodyCase {
  DecodeBodyCase(id: id, native: native, diagnosticCount: diagnosticCount) { body, _ in
    let (value, diagnostics) = decode(body).pair
    guard let value else { return (diagnostics, diagnostics.hasErrors) }
    return (diagnostics, check(value))
  }
}

/// The ranges of the last case in the file, for the JSON source and for
/// the native source.
private func fooRanges(_ filename: String) -> WithFooRanges {
  let isJSON = filename == "test.json"
  func range(_ json: (Int, Int), _ native: (Int, Int)) -> HCLRange {
    isJSON ? makeRange(filename, json.0, json.1) : makeRange(filename, native.0, native.1)
  }
  return WithFooRanges(
    foo: FooRanges(
      type: "foo_type",
      typeLabelRange: range((9, 19), (5, 15)),
      name: "foo_name",
      nameLabelRange: range((21, 31), (16, 26)),
      definitionRange: range((32, 33), (1, 26)),
      typeRange: range((2, 7), (1, 4)),
      attribute: "foo",
      attributeRange: range((33, 46), (29, 42)),
      attributeNameRange: range((33, 40), (29, 34)),
      attributeValueRange: range((41, 46), (37, 42))))
}

private let nameErmintrude = "name = \"Ermintrude\""

private let decodeBodyCases: [DecodeBodyCase] = [
  decoding("{}", "", Empty.self, 0) { $0 == Empty() },
  // name is required
  decoding("{}#01", "", RequiredName.self, 1),
  // name nil
  decoding("{}#02", "", PointerName.self, 0) { $0.name == nil },
  // name optional
  decoding("{}#03", "", OptionalName.self, 0) { $0.name == "" },
  decoding("{}#04", "", WithNameExpression.self, 0) { value in
    guard let name = value.name else { return false }
    return name.evaluate().value.isNull
  },
  decoding("{\"name\":\"Ermintrude\"}", nameErmintrude, WithNameExpression.self, 0) { value in
    guard let name = value.name else { return false }
    return name.evaluate().value == .string("Ermintrude")
  },
  decoding("{\"name\":\"Ermintrude\"}#01", nameErmintrude, RequiredName.self, 0) {
    $0.name == "Ermintrude"
  },
  // Extraneous "age" property
  decoding(
    "{\"age\":23,\"name\":\"Ermintrude\"}", "age = 23\n" + nameErmintrude, RequiredName.self, 1),
  decoding(
    "{\"age\":50,\"name\":\"Ermintrude\"}", "age = 50\n" + nameErmintrude,
    NameAndRemainingAttributes.self, 0
  ) { $0.name == "Ermintrude" && $0.attributes.count == 1 && $0.attributes["age"] != nil },
  decoding(
    "{\"age\":50,\"name\":\"Ermintrude\"}#01", "age = 50\n" + nameErmintrude,
    NameAndRemainingBody.self, 0
  ) { value in
    guard let attributes = value.remain?.attributesOnly().value else { return false }
    return value.name == "Ermintrude" && attributes.count == 1 && attributes["age"] != nil
  },
  decoding(
    "{\"living\":true,\"name\":\"Ermintrude\"}", "living = true\n" + nameErmintrude,
    NameAndRemainingValues.self, 0
  ) { $0 == NameAndRemainingValues(name: "Ermintrude", remain: ["living": .true]) },
  decoding(
    "{\"age\":50,\"name\":\"Ermintrude\"}#02", "age = 50\n" + nameErmintrude,
    NameBodyAndRemain.self, 0
  ) { value in
    guard let attributes = value.body?.attributesOnly().value else { return false }
    return value.name == "Ermintrude" && attributes.count == 2 && attributes["name"] != nil
      && attributes["age"] != nil
  },
  // Generating no diagnostics is good enough for this one.
  decoding("{\"noodle\":{}}", "noodle {}", RequiredNoodle.self, 0),
  // Generating no diagnostics is good enough for this one.
  decoding("{\"noodle\":[{}]}", "noodle {}", RequiredNoodle.self, 0),
  // Generating one diagnostic is good enough for this one.
  decoding("{\"noodle\":[{},{}]}", "noodle {}\nnoodle {}", RequiredNoodle.self, 1),
  // Generating one diagnostic is good enough for this one.
  decoding("{}#05", "", RequiredNoodle.self, 1),
  // Generating one diagnostic is good enough for this one.
  decoding("{\"noodle\":[]}", "", RequiredNoodle.self, 1),
  decoding("{\"noodle\":{}}#01", "noodle {}", PointerNoodle.self, 0) { $0.noodle != nil },
  decoding("{\"noodle\":[{}]}#01", "noodle {}", PointerNoodle.self, 0) { $0.noodle != nil },
  decoding("{\"noodle\":[]}#01", "", PointerNoodle.self, 0) { $0.noodle == nil },
  // Generating one diagnostic is good enough for this one.
  decoding("{\"noodle\":[{},{}]}#01", "noodle {}\nnoodle {}", PointerNoodle.self, 1),
  decoding("{\"noodle\":[]}#02", "", NoodleList.self, 0) { $0.noodle.isEmpty },
  decoding("{\"noodle\":[{}]}#02", "noodle {}", NoodleList.self, 0) { $0.noodle.count == 1 },
  decoding("{\"noodle\":[{},{}]}#02", "noodle {}\nnoodle {}", NoodleList.self, 0) {
    $0.noodle.count == 2
  },
  // Generating two diagnostics is good enough for this one. (One for the
  // missing noodle block and the other for the JSON serialization detecting
  // the missing level of hierarchy for the label. The native syntax gives
  // one for the missing label instead.)
  decoding("{\"noodle\":{}}#02", "noodle {}", LabelledNoodle.self, 2),
  decoding("{\"noodle\":{\"foo_foo\":{}}}", "noodle \"foo_foo\" {}", LabelledNoodle.self, 0) {
    $0.noodle.name == "foo_foo"
  },
  // One diagnostic is enough for this one.
  decoding(
    "{\"noodle\":{\"bar_baz\":{},\"foo_foo\":{}}}", "noodle \"bar_baz\" {}\nnoodle \"foo_foo\" {}",
    LabelledNoodle.self, 1),
  decoding(
    "{\"noodle\":{\"bar_baz\":{},\"foo_foo\":{}}}#01",
    "noodle \"bar_baz\" {}\nnoodle \"foo_foo\" {}", LabelledNoodles.self, 0
  ) { value in
    let names = value.noodles.map(\.name)
    return names.count == 2 && Set(names) == ["foo_foo", "bar_baz"]
  },
  decoding(
    "{\"noodle\":{\"foo_foo\":{\"type\":\"rice\"}}}", "noodle \"foo_foo\" {\n  type = \"rice\"\n}",
    TypedNoodle.self, 0
  ) { $0.noodle.name == "foo_foo" && $0.noodle.type == "rice" },
  decodingMap(
    "{\"age\":34,\"name\":\"Ermintrude\"}", "age = 34\n" + nameErmintrude, 0,
    decode: { HCLDecoder().decode([String: String].self, from: $0) },
    check: { (value: [String: String]) in value == ["name": "Ermintrude", "age": "34"] }),
  decodingMap(
    "{\"age\":89,\"name\":\"Ermintrude\"}", "age = 89\n" + nameErmintrude, 0,
    decode: { $0.attributesOnly().map { $0 } },
    check: { (value: [String: HCLAttribute]) in
      value.count == 2 && value["name"] != nil && value["age"] != nil
    }),
  decodingMap(
    "{\"age\":13,\"name\":\"Ermintrude\"}", "age = 13\n" + nameErmintrude, 0,
    decode: { $0.attributesOnly().map { $0.mapValues(\.expression) } },
    check: { (value: [String: any HCLExpression]) in
      value.count == 2 && value["name"] != nil && value["age"] != nil
    }),
  decodingMap(
    "{\"living\":true,\"name\":\"Ermintrude\"}#01", "living = true\n" + nameErmintrude, 0,
    decode: { HCLDecoder().decode([String: CtyValue].self, from: $0) },
    check: { (value: [String: CtyValue]) in
      value == ["name": .string("Ermintrude"), "living": .true]
    }),
  // Go HCL has four more cases here, which decode into a value that the
  // test fills first: "Retain nested block", "Retain values in nested
  // block", "Retain values in nested block list" and "Remove additional
  // elements from the list". swift-hcl always decodes into a new value
  // (see "Differences from the Go libraries" in README.md).
  // Make sure decoding value slices works the same as pointer slices.
  decoding(
    "{\"nested\":[{\"b\":\"bar\"},{\"b\":\"baz\"}]}",
    "nested {\n  b = \"bar\"\n}\nnested {\n  b = \"baz\"\n}", WithListOfNestedBlocks.self, 0
  ) { $0.nested.first?.b == "bar" && $0.nested.count == 2 },
  decodingInFile(
    "{\"foo\":{\"foo_type\":{\"foo_name\":{\"value\":\"foo\"}}}}",
    "foo \"foo_type\" \"foo_name\" { value = \"foo\" }", WithFooRanges.self, 0
  ) { value, filename in value == fooRanges(filename) },
]

@Test("TestDecodeBody", arguments: decodeBodyCases.indices)
func decodeBody(index: Int) {
  let testCase = decodeBodyCases[index]
  let json = testCase.id.split(separator: "#", maxSplits: 1)[0]
  let (jsonFile, jsonParseDiagnostics) = HCLJSON.parseConfiguration(
    Array(json.utf8), filename: "test.json"
  ).pair
  #expect(jsonParseDiagnostics.isEmpty, "\(jsonParseDiagnostics)")
  let (file, parseDiagnostics) = HCLSyntax.parseConfiguration(
    Array((testCase.native + "\n").utf8), filename: "test.hcl"
  ).pair
  #expect(parseDiagnostics.isEmpty, "\(parseDiagnostics)")
  for (body, filename) in [(jsonFile.body, "test.json"), (file.body, "test.hcl")] {
    let (diagnostics, ok) = testCase.run(body, filename)
    #expect(diagnostics.count == testCase.diagnosticCount, "\(filename): \(diagnostics)")
    #expect(ok, "wrong result for \(filename)")
  }
}
