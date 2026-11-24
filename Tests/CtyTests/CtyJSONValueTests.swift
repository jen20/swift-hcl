import Cty
import Foundation
import Testing

@Suite struct CtyJSONValueTests {
  struct Case: CustomTestStringConvertible, Sendable {
    let value: CtyValue
    let type: CtyType
    let want: String
    let decoded: CtyValue

    init(_ value: CtyValue, _ type: CtyType, _ want: String, _ decoded: CtyValue) {
      self.value = value
      self.type = type
      self.want = want
      self.decoded = decoded
    }

    var testDescription: String { id }

    /// The ID of the case. The capsule case has a fixed ID, in the form
    /// that go-cty names it.
    var id: String {
      if type == CtyJSONValueTests.bytesType {
        return #"cty.CapsuleVal(cty.Capsule("bytes", reflect.TypeOf([]byte(nil))), "#
          + #"&[]uint8{0x68, 0x65, 0x6c, 0x6c, 0x6f}) to cty.Capsule("bytes", "#
          + #"reflect.TypeOf([]byte(nil)))"#
      }
      return "\(value.debugDescription) to \(type.debugDescription)"
    }
  }

  static let bytesType = CtyType.capsule("bytes", Data.self)
  static let bytesValue = CtyValue.capsule(bytesType, Data("hello".utf8))

  static let valueJSONableCases: [Case] = try! [
    // Primitives
    Case(.string("hello"), .string, #""hello""#, .string("hello")),
    Case(.string(""), .string, #""""#, .string("")),
    Case(.string("15"), .number, "15", .number(15)),
    Case(.string("true"), .bool, "true", .true),
    Case(.string("1"), .bool, "true", .true),
    Case(.null(.string), .string, "null", .null(.string)),
    Case(.number(2), .number, "2", .number(2)),
    Case(.number(2.5), .number, "2.5", .number(2.5)),
    Case(.number(5), .string, #""5""#, .string("5")),
    Case(.true, .bool, "true", .true),
    Case(.false, .bool, "false", .false),
    Case(.true, .string, #""true""#, .string("true")),

    // Lists
    Case(.list([.true, .false]), .list(.bool), "[true,false]", .list([.true, .false])),
    Case(.emptyList(of: .bool), .list(.bool), "[]", .emptyList(of: .bool)),
    Case(
      .list([.true, .false]), .list(.string), #"["true","false"]"#,
      .list([.string("true"), .string("false")])),

    // Sets
    Case(.set([.true, .false]), .set(.bool), "[false,true]", .set([.true, .false])),
    Case(.emptySet(of: .bool), .set(.bool), "[]", .emptySet(of: .bool)),

    // Tuples
    Case(
      .tuple([.true, .number(5)]), .tuple([.bool, .number]), "[true,5]",
      .tuple([.true, .number(5)])),
    Case(.emptyTuple, .emptyTuple, "[]", .emptyTuple),

    // Maps
    Case(.emptyMap(of: .bool), .map(.bool), "{}", .emptyMap(of: .bool)),
    Case(
      .map(["yes": .true, "no": .false]), .map(.bool), #"{"no":false,"yes":true}"#,
      .map(["yes": .true, "no": .false])),
    Case(.null(.map(.bool)), .map(.bool), "null", .null(.map(.bool))),

    // Objects
    Case(.emptyObject, .emptyObject, "{}", .emptyObject),
    Case(
      .object(["bool": .true, "number": .zero]), .object(["bool": .bool, "number": .number]),
      #"{"bool":true,"number":0}"#, .object(["bool": .true, "number": .zero])),

    // Capsules
    Case(bytesValue, bytesType, #""aGVsbG8=""#, bytesValue),

    // Encoding into dynamic produces type information wrapper
    Case(.true, .dynamic, #"{"value":true,"type":"bool"}"#, .true),
    Case(
      .string("hello"), .dynamic, #"{"value":"hello","type":"string"}"#,
      .string("hello")),
    Case(.number(5), .dynamic, #"{"value":5,"type":"number"}"#, .number(5)),
    Case(
      .list([.true, .false]), .dynamic,
      #"{"value":[true,false],"type":["list","bool"]}"#, .list([.true, .false])),
    Case(
      .list([.true, .false]), .list(.dynamic),
      #"[{"value":true,"type":"bool"},{"value":false,"type":"bool"}]"#, .list([.true, .false])),
    Case(
      .object(["static": .true, "dynamic": .true]),
      .object(["static": .bool, "dynamic": .dynamic]),
      #"{"dynamic":{"value":true,"type":"bool"},"static":true}"#,
      .object(["static": .true, "dynamic": .true])),
    Case(
      .object(["static": .true, "dynamic": .true]), .dynamic,
      #"{"value":{"dynamic":true,"static":true},"type":["object",{"dynamic":"bool","static":"bool"}]}"#,
      .object(["static": .true, "dynamic": .true])),
  ]

  @Test("TestValueJSONable", arguments: valueJSONableCases)
  func valueJSONable(test: Case) throws {
    let gotJSON = try test.value.jsonEncoded(as: test.type)
    let got = String(decoding: gotJSON, as: UTF8.self)
    #expect(got == test.want)

    let newValue = try CtyValue(json: gotJSON, as: test.type)

    // Capsule values compare by identity, which does not survive
    // encoding, so compare the encapsulated values.
    if newValue.type == Self.bytesType {
      #expect(newValue.encapsulatedValue as? Data == test.decoded.encapsulatedValue as? Data)
    } else {
      #expect(newValue == test.decoded)
    }
  }

  // MARK: More tests. The expected results are those of go-cty v1.19.0
  // with Go 1.27.

  struct DecodeErrorCase: CustomTestStringConvertible, Sendable {
    let json: String
    let type: CtyType
    let path: CtyPath
    let message: String

    init(_ json: String, _ type: CtyType, _ path: CtyPath, _ message: String) {
      self.json = json
      self.type = type
      self.path = path
      self.message = message
    }

    var testDescription: String { "\(json) as \(type.debugDescription)" }
  }

  static let decodeErrorCases: [DecodeErrorCase] = [
    DecodeErrorCase(
      "[!]", .list(.number), [.index(.number(0))],
      "failed to read list value: invalid character '!' looking for beginning of value"),
    DecodeErrorCase(
      "[1,]", .list(.number), [.index(.number(1))],
      "failed to read list value: invalid character ',' looking for beginning of value"),
    DecodeErrorCase(
      #"{"a":1,}"#, .map(.number), [.index(.unknown(.string))],
      "failed to read map key: invalid character ',' looking for beginning of value"),
    DecodeErrorCase(#""x""#, .number, [], "a number is required"),
    DecodeErrorCase("true", .number, [], "number is required"),
    DecodeErrorCase("1", .bool, [], "bool is required"),
    DecodeErrorCase(#""yes""#, .bool, [], "a bool is required"),
    DecodeErrorCase(
      #""TRUE""#, .bool, [], #"a bool is required; to convert from string, use lowercase "true""#),
    DecodeErrorCase("[1]", .string, [], "string is required"),
    DecodeErrorCase("{}", .list(.string), [], "missing expected ["),
    DecodeErrorCase("[]", .map(.string), [], "missing expected {"),
    DecodeErrorCase(#"{"b":1}"#, .object(["a": .number]), [], #"unsupported attribute "b""#),
    DecodeErrorCase("[1,2]", .tuple([.number]), [], "too many tuple elements (need 1)"),
    DecodeErrorCase("[[]]", .list(.tuple([.number])), [], "not enough tuple elements (need 1)"),
    DecodeErrorCase(
      #"{"a":[[]]}"#, .object(["a": .list(.tuple([.number]))]), [.attribute("a")],
      "not enough tuple elements (need 1)"),
    DecodeErrorCase(#"[1,"x"]"#, .list(.number), [.index(.number(1))], "a number is required"),
    DecodeErrorCase(
      #"{"a":"x"}"#, .object(["a": .number]), [.attribute("a")], "a number is required"),
    DecodeErrorCase(
      #"{"value":1}"#, .dynamic, [], "missing type in dynamically-typed value"),
    DecodeErrorCase(
      #"{"type":"number"}"#, .dynamic, [], "missing value in dynamically-typed value"),
    DecodeErrorCase(
      #"{"type":"foo","value":1}"#, .dynamic, [],
      #"failed to decode type for dynamic value: invalid primitive type name "foo""#),
    DecodeErrorCase(
      #"{"x":1}"#, .dynamic, [], #"invalid key "x" in dynamically-typed value"#),
    DecodeErrorCase("1", .dynamic, [], "missing expected {"),
    DecodeErrorCase(
      #"{"type":"number","value":"x"}"#, .dynamic, [], "a number is required"),
    DecodeErrorCase(
      #"{"type":"bool","value":true,"type":"number"}"#, .dynamic, [],
      "number is required"),
    DecodeErrorCase(
      #"[{"type":["list","number"],"value":["x"]}]"#, .list(.dynamic),
      [.index(.number(0)), .index(.number(0))], "a number is required"),
    DecodeErrorCase(
      #"[["x"]]"#, .list(.list(.number)), [.index(.number(0)), .index(.number(0))],
      "a number is required"),
    DecodeErrorCase(#"{"a":1}"#, .map(.bool), [.index(.string("a"))], "bool is required"),
    DecodeErrorCase("[true]", .set(.number), [.index(.unknown(.number))], "number is required"),
    DecodeErrorCase("", .number, [], "unexpected end of JSON input"),
    DecodeErrorCase(
      "[ ", .list(.number), [.index(.number(0))],
      "failed to read list value: unexpected end of JSON input"),
    DecodeErrorCase(
      "[1,", .list(.number), [.index(.number(1))],
      "failed to read list value: unexpected end of JSON input"),
    DecodeErrorCase(
      #"{"a":1"#, .map(.number), [.index(.unknown(.string))],
      "failed to read map key: unexpected end of JSON input"),
    DecodeErrorCase(
      #"{"a""#, .map(.number), [.index(.string("a"))],
      "failed to read map value: unexpected end of JSON input"),
    DecodeErrorCase(
      #"{"a"#, .map(.number), [.index(.unknown(.string))],
      "failed to read map key: unexpected end of JSON input"),
    DecodeErrorCase("[1}", .list(.number), [], "invalid character '}' after array element"),
    DecodeErrorCase(
      #"{"a":1]"#, .map(.number), [], "invalid character ']' after object key:value pair"),
    DecodeErrorCase(
      #"{"a":[}"#, .map(.number), [.index(.string("a"))],
      "failed to read map value: invalid character '}' looking for beginning of value"),
    DecodeErrorCase(
      #"["a"#, .list(.number), [.index(.number(0))],
      "failed to read list value: unexpected end of JSON input"),
    DecodeErrorCase("[truex]", .list(.number), [.index(.number(0))], "number is required"),
    DecodeErrorCase(
      "[1x]", .list(.number), [.index(.number(1))],
      "failed to read list value: invalid character 'x' after array element"),
    DecodeErrorCase(
      "[01]", .list(.number), [.index(.number(1))],
      "failed to read list value: invalid character '1' after array element"),
    DecodeErrorCase(
      "[1.5e+]", .list(.number), [.index(.number(0))],
      "failed to read list value: invalid character ']' in numeric literal"),
    DecodeErrorCase(
      "[nan]", .list(.number), [.index(.number(0))],
      "failed to read list value: invalid character 'a' in literal null (expecting 'u')"),
    DecodeErrorCase(
      #"{"a":tru}"#, .map(.number), [.index(.string("a"))],
      "failed to read map value: invalid character '}' in literal true (expecting 'e')"),
    DecodeErrorCase(
      "[\"a\u{0}\"]", .list(.string), [.index(.number(0))],
      #"failed to read list value: invalid character '\x00' in string"#),
    DecodeErrorCase(
      "[\"" + esc("u00") + "\"]", .list(.string), [.index(.number(0))],
      "failed to read list value: invalid escape sequence `" + esc("u00") + "\"]` in string"),
    DecodeErrorCase(
      "[\"" + esc("x") + "\"]", .list(.string), [.index(.number(0))],
      "failed to read list value: invalid escape sequence `" + esc("x") + "` in string"),
    DecodeErrorCase(
      "[{1:2}]", .list(.map(.number)), [.index(.number(0))],
      "failed to read list value: invalid character '1' looking for beginning of object key string"),
    DecodeErrorCase(
      #"[{"a" 1}]"#, .list(.map(.number)), [.index(.number(0))],
      "failed to read list value: invalid character '1' after object key"),
    // go-cty stops the program here. This decode throws instead.
    DecodeErrorCase(
      #"[{"value":1,"type":"number"},{"value":"a","type":"string"}]"#, .list(.dynamic),
      [], "inconsistent list element types (number then string)"),
  ]

  @Test("Decode errors", arguments: decodeErrorCases)
  func decodeError(test: DecodeErrorCase) {
    #expect {
      try CtyValue(json: test.json.utf8, as: test.type)
    } throws: { error in
      guard let error = error as? CtyPathError else { return false }
      return error.path == test.path && error.message == test.message
    }
  }

  struct DecodeCase: CustomTestStringConvertible, Sendable {
    let json: String
    let type: CtyType
    let want: CtyValue

    init(_ json: String, _ type: CtyType, _ want: CtyValue) {
      self.json = json
      self.type = type
      self.want = want
    }

    var testDescription: String { "\(json) as \(type.debugDescription)" }
  }

  static let decodeCases: [DecodeCase] = try! [
    // Text after the first value is ignored, as in go-cty.
    DecodeCase("1 2", .number, .number(1)),
    DecodeCase("[1] x", .list(.number), .list([.number(1)])),
    DecodeCase(#""x" y"#, .string, .string("x")),
    DecodeCase(" null ", .number, .null(.number)),
    DecodeCase(#""1.5""#, .number, .number(1.5)),
    DecodeCase("1.5", .string, .string("1.5")),
    DecodeCase("true", .string, .string("true")),
    DecodeCase(#""1""#, .bool, .true),
    DecodeCase(#""0""#, .bool, .false),
    DecodeCase("[1e1000]", .list(.number), .list([try! .number(parsing: "1e1000")])),
    DecodeCase(#"{"a":1,"a":"2"}"#, .map(.number), .map(["a": .number(2)])),
    DecodeCase(#"{"a":1,"a":"2"}"#, .object(["a": .string]), .object(["a": .string("2")])),
    DecodeCase(#"{"value":null,"type":"string"}"#, .dynamic, .null(.string)),
    DecodeCase("null", .dynamic, .null(.dynamic)),
    DecodeCase("[true,false,true]", .set(.bool), .set([.false, .true])),
    DecodeCase(
      #"{"a":null}"#, .object(["a": .string, "b": .number]),
      .object(["a": .null(.string), "b": .null(.number)])),
    DecodeCase(
      #"{"type":"dynamic","value":{"type":"bool","value":true}}"#, .dynamic, .true),
    DecodeCase(
      "[\"" + esc("ud800") + "\"]", .list(.string), .list([.string("\u{FFFD}")])),
    DecodeCase(
      "[\"" + esc("ud800") + esc("u0041") + "\"]", .list(.string),
      .list([.string("\u{FFFD}A")])),
    DecodeCase(
      "[\"" + esc("ud800") + esc("udc00") + "\"]", .list(.string),
      .list([.string("\u{10000}")])),
    DecodeCase(
      "[\"" + esc("t") + esc("/") + esc("\"") + "\"]", .list(.string),
      .list([.string("\t/\"")])),
  ]

  @Test("Decode", arguments: decodeCases)
  func decode(test: DecodeCase) throws {
    #expect(try CtyValue(json: test.json.utf8, as: test.type) == test.want)
  }

  @Test func decodeMatchesAttributeNamesByScalars() throws {
    // The decoder compares the bytes of a key with the attribute names,
    // which are in NFC. A key in NFD is not the attribute, though Swift
    // String == finds them equal. Checked against go-cty with Go 1.27.
    let type = CtyType.object(["\u{E9}": .string])
    #expect(
      try CtyValue(json: #"{"\#u{E9}": "x"}"#.utf8, as: type) == .object(["\u{E9}": .string("x")]))
    do {
      _ = try CtyValue(json: #"{"e\#u{301}": "x"}"#.utf8, as: type)
      Issue.record("an NFD key decoded")
    } catch {
      #expect(
        Array("\(error)".unicodeScalars)
          == Array("unsupported attribute \"e\u{301}\"".unicodeScalars))
    }
  }

  @Test func decodeInvalidUTF8() throws {
    let json: [UInt8] = [0x22, 0x61, 0xFF, 0xE2, 0x82, 0x22]
    #expect(try CtyValue(json: json, as: .string) == .string("a\u{FFFD}\u{FFFD}\u{FFFD}"))
  }

  struct EncodeErrorCase: CustomTestStringConvertible, Sendable {
    let value: CtyValue
    let type: CtyType
    let path: CtyPath
    let message: String

    init(_ value: CtyValue, _ type: CtyType, _ path: CtyPath, _ message: String) {
      self.value = value
      self.type = type
      self.path = path
      self.message = message
    }

    var testDescription: String { "\(value.debugDescription) to \(type.debugDescription)" }
  }

  static let encodeErrorCases: [EncodeErrorCase] = try! [
    EncodeErrorCase(.positiveInfinity, .number, [], "cannot serialize infinity as JSON"),
    EncodeErrorCase(
      .positiveInfinity, .dynamic, [],
      "failed to serialize value: cannot serialize infinity as JSON"),
    EncodeErrorCase(.unknown(.string), .string, [], "value is not known"),
    EncodeErrorCase(.unknown(.string), .dynamic, [], "value is not known"),
    EncodeErrorCase(.dynamic, .dynamic, [], "value is not known"),
    EncodeErrorCase(
      .string("a").marked(1), .string, [], "value has marks, so it cannot be serialized as JSON"),
    EncodeErrorCase(
      .string("a").marked(1), .dynamic, [],
      "value has marks, so it cannot be serialized as JSON"),
    EncodeErrorCase(
      .list([.unknown(.string)]), .list(.string), [.index(.number(0))], "value is not known"),
    EncodeErrorCase(
      .list([.unknown(.string)]), .dynamic, [],
      "failed to serialize value: value is not known"),
    EncodeErrorCase(
      .list([.list([.unknown(.string)])]), .list(.dynamic), [.index(.number(0))],
      "failed to serialize value: value is not known"),
    EncodeErrorCase(
      .object(["a": .list([.number(1).marked(1)])]), .object(["a": .list(.number)]),
      [.attribute("a"), .index(.number(0))],
      "value has marks, so it cannot be serialized as JSON"),
    EncodeErrorCase(
      .object(["a": .positiveInfinity]), .object(["a": .number]), [.attribute("a")],
      "cannot serialize infinity as JSON"),
    EncodeErrorCase(
      .list([.capsule(CtyJSONValueTests.bytesType, Data())]), .dynamic, [],
      "failed to serialize type: a capsule type has no JSON form: bytes"),
  ]

  @Test("Encode errors", arguments: encodeErrorCases)
  func encodeError(test: EncodeErrorCase) {
    #expect {
      try test.value.jsonEncoded(as: test.type)
    } throws: { error in
      guard let error = error as? CtyPathError else { return false }
      return error.path == test.path && error.message == test.message
    }
  }

  static let encodeCases: [(CtyValue, CtyType, String)] = try! [
    (try! .number(parsing: "1e30"), .number, "1000000000000000000000000000000"),
    (try! .number(parsing: "1.5e-10"), .number, "0.00000000015"),
    (try! .number(parsing: "-0"), .number, "-0"),
    (.number(0.1), .number, "0.1"),
    (
      try! .number(parsing: "123456789012345678901234567890.5"), .number,
      "123456789012345678901234567890.5"
    ),
    (.null(.dynamic), .dynamic, "null"),
    (.null(.string), .dynamic, #"{"value":null,"type":"string"}"#),
    (
      .map(["b": .true, "a": .false]), .map(.dynamic),
      #"{"a":{"value":false,"type":"bool"},"b":{"value":true,"type":"bool"}}"#
    ),
    (
      .object(["a": .list([.null(.string)])]), .object(["a": .list(.dynamic)]),
      #"{"a":[{"value":null,"type":"string"}]}"#
    ),
    (.string("a\u{7F}\u{80}\u{FFFD}/"), .string, "\"a\u{7F}\u{80}\u{FFFD}/\""),
  ]

  @Test("Encode", arguments: encodeCases)
  func encode(value: CtyValue, type: CtyType, want: String) throws {
    #expect(String(decoding: try value.jsonEncoded(as: type), as: UTF8.self) == want)
  }

  @Test func encodeEscapes() throws {
    let value = CtyValue.string("<>&\u{2028}\u{1}é\"\\\t\n\u{8}\u{C}\r")
    let want =
      "\"" + esc("u003c") + esc("u003e") + esc("u0026") + esc("u2028") + esc("u0001") + "é"
      + esc("\"") + esc("\\") + esc("t") + esc("n") + esc("b") + esc("f") + esc("r") + "\""
    #expect(String(decoding: try value.jsonEncoded(as: .string), as: UTF8.self) == want)
  }

  @Test func encodeObjectNamesInByteOrder() throws {
    let value = CtyValue.object(["é": .true, "z": .true, "a<": .false])
    let want =
      #"{"value":{"a"# + esc("u003c")
      + #"":false,"z":true,"é":true},"type":["object",{"a"# + esc("u003c")
      + #"":"bool","z":"bool","é":"bool"}]}"#
    #expect(
      String(decoding: try value.jsonEncoded(as: .dynamic), as: UTF8.self) == want)
  }

  struct NotCodable: Sendable {}

  @Test func capsuleNotCodable() throws {
    let type = CtyType.capsule("thing", NotCodable.self)
    #expect(throws: CtyPathError.self) {
      try CtyValue.list([.capsule(type, NotCodable())]).jsonEncoded(as: .list(type))
    }
    #expect(throws: CtyPathError.self) {
      try CtyValue(json: "[1]".utf8, as: .list(type))
    }
  }

  @Test func deeplyNestedValue() throws {
    let depth = 100_000
    var value = CtyValue.string("deep")
    var type = CtyType.string
    for level in 0..<depth {
      switch level % 4 {
      case 0:
        value = try .list([value])
        type = .list(type)
      case 1:
        value = .object(["a": value, "b": .true])
        type = .object(["a": type, "b": .bool])
      case 2:
        value = .tuple([.number(level), value])
        type = .tuple([.number, type])
      default:
        value = try .map(["k": value])
        type = .map(type)
      }
    }
    let json = try value.jsonEncoded(as: type)
    #expect(try CtyValue(json: json, as: type) == value)
  }

  @Test func deeplyNestedDynamicValue() throws {
    let depth = 100_000
    var value = CtyValue.true
    for _ in 0..<depth {
      value = try .list([value])
    }
    let json = try value.jsonEncoded(as: .dynamic)
    #expect(try CtyValue(json: json, as: .dynamic) == value)

    // A list of dynamic values, each in its own wrapper.
    var nested = CtyValue.true
    var type = CtyType.bool
    for _ in 0..<1000 {
      nested = try .list([nested])
      type = .list(type)
    }
    let wrapped = try nested.jsonEncoded(as: .list(.dynamic))
    #expect(try CtyValue(json: wrapped, as: .list(.dynamic)) == nested)
  }

  @Test func deeplyNestedSyntaxError() throws {
    let depth = 100_000
    let json = String(repeating: "[", count: depth) + "!" + String(repeating: "]", count: depth)
    var type = CtyType.number
    for _ in 0..<depth { type = .list(type) }
    #expect {
      try CtyValue(json: json.utf8, as: type)
    } throws: { error in
      guard let error = error as? CtyPathError else { return false }
      return error.path == [.index(.number(0))]
        && error.message
          == "failed to read list value: invalid character '!' looking for beginning of value"
    }
  }
}

/// A JSON escape: a backslash, then the text. The test source cannot hold
/// some of the escapes as they are.
private func esc(_ text: String) -> String { "\\" + text }
