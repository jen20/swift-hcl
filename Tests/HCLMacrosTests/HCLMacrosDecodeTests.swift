// The cases are those of HCLTests/HCLTypedDecodeTests.swift, which has the
// notes on the cases. There, each type writes its `hclFields` list. Here,
// `@HCLDecodable` writes it from the field macros, and the types are the
// same otherwise.

import Cty
import HCL
import HCLMacros
import Testing

@HCLDecodable
private struct Empty: Equatable {}

@HCLDecodable
private struct WithNameExpression {
  @HCLAttribute let name: (any HCLExpression)?
}

@HCLDecodable
private struct WithTwoAttributes: Equatable {
  @HCLAttribute(default: "") let a: String
  @HCLAttribute(default: "") let b: String
}

@HCLDecodable
private struct WithListOfNestedBlocks {
  @HCLBlock let nested: [WithTwoAttributes]
}

@HCLDecodable
private struct RequiredName: Equatable {
  @HCLAttribute let name: String
}

@HCLDecodable
private struct PointerName: Equatable {
  @HCLAttribute let name: String?
}

@HCLDecodable
private struct OptionalName: Equatable {
  @HCLAttribute(default: "") let name: String
}

@HCLDecodable
private struct NameAndRemainingAttributes {
  @HCLAttribute let name: String
  @HCLRemainingBody let attributes: [String: HCLAttribute]
}

@HCLDecodable
private struct NameAndRemainingBody {
  @HCLAttribute let name: String
  @HCLRemainingBody let remain: (any HCLBody)?
}

@HCLDecodable
private struct NameAndRemainingValues: Equatable {
  @HCLAttribute let name: String
  @HCLRemainingBody let remain: [String: CtyValue]
}

@HCLDecodable
private struct NameBodyAndRemain {
  @HCLAttribute let name: String
  @HCLBody let body: (any HCLBody)?
  @HCLRemainingBody let remain: (any HCLBody)?
}

@HCLDecodable
private struct RequiredNoodle {
  @HCLBlock let noodle: Empty
}

@HCLDecodable
private struct PointerNoodle {
  @HCLBlock let noodle: Empty?
}

@HCLDecodable
private struct NoodleList {
  @HCLBlock let noodle: [Empty]
}

@HCLDecodable
private struct NamedNoodle {
  @HCLLabel let name: String
}

@HCLDecodable
private struct LabelledNoodle {
  @HCLBlock let noodle: NamedNoodle
}

@HCLDecodable
private struct LabelledNoodles {
  @HCLBlock("noodle") let noodles: [NamedNoodle]
}

@HCLDecodable
private struct NamedTypedNoodle {
  @HCLLabel let name: String
  @HCLAttribute let type: String
}

@HCLDecodable
private struct TypedNoodle {
  @HCLBlock let noodle: NamedTypedNoodle
}

@HCLDecodable
private struct FooRanges: Equatable {
  @HCLLabel let type: String
  @HCLLabelRange("type") let typeLabelRange: HCLRange
  @HCLLabel let name: String
  @HCLLabelRange("name") let nameLabelRange: HCLRange

  @HCLDefinitionRange let definitionRange: HCLRange
  @HCLTypeRange let typeRange: HCLRange

  @HCLAttribute("value") let attribute: String
  @HCLAttributeRange("value") let attributeRange: HCLRange
  @HCLAttributeNameRange("value") let attributeNameRange: HCLRange
  @HCLAttributeValueRange("value") let attributeValueRange: HCLRange
}

@HCLDecodable
private struct WithFooRanges: Equatable {
  @HCLBlock let foo: FooRanges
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
