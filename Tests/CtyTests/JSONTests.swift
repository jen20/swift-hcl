import Cty
import Testing

@Suite struct JSONTests {
  static let typeJSONableCases: [(CtyType, String)] = [
    (.string, #""string""#),
    (.number, #""number""#),
    (.bool, #""bool""#),
    (.list(.bool), #"["list","bool"]"#),
    (.map(.bool), #"["map","bool"]"#),
    (.set(.bool), #"["set","bool"]"#),
    (.list(.map(.bool)), #"["list",["map","bool"]]"#),
    (.tuple([.bool, .string]), #"["tuple",["bool","string"]]"#),
    (
      .object(["bool": .bool, "string": .string]), #"["object",{"bool":"bool","string":"string"}]"#
    ),
    (
      .object(["bool": .bool, "string": .string], optional: ["string", "bool"]),
      #"["object",{"bool":"bool","string":"string"},["bool","string"]]"#
    ),
    (.dynamic, #""dynamic""#),
  ]

  @Test("TestTypeJSONable", arguments: typeJSONableCases)
  func typeJSONable(type: CtyType, want: String) throws {
    let result = try type.jsonEncoded()
    #expect(String(decoding: result, as: UTF8.self) == want)

    let decoded = try CtyType(json: result)
    #expect(decoded == type)
  }

  // The results of go-cty with Go 1.27 for type descriptions that are not
  // valid.
  static let typeJSONErrorCases: [(String, String)] = [
    (#""foo""#, #"invalid primitive type name "foo""#),
    (#""bool" 1"#, "extraneous data after type description"),
    (#""bool" x"#, "extraneous data after type description"),
    (#"["list"]"#, "invalid character ']' looking for beginning of value"),
    (#"["list","bool",1]"#, "unexpected extra data in type description"),
    (#"["list","bool"] x"#, "unexpected extra data in type description"),
    (#"["foo","bool"]"#, "invalid complex type kind name"),
    ("[1]", "invalid complex type kind name"),
    ("[]", "invalid complex type kind name"),
    ("{}", "invalid complex type description"),
    (#"["object",{"a":"bool"},["a"],1]"#, "unexpected extra data in type description"),
    (
      #"["object",{"a":"bool"},"x"]"#,
      "an array with the names of the optional attributes is required, but the JSON has a string"
    ),
    (
      #"["object",{"a":"bool"},{}]"#,
      "an array with the names of the optional attributes is required, but the JSON has an object"
    ),
    (
      #"["object",{"a":"bool"},[1]]"#,
      "the name of an optional attribute is required, but the JSON has a number"
    ),
    (
      #"["object",{"a":"bool"},[[]]]"#,
      "the name of an optional attribute is required, but the JSON has an array"
    ),
    (
      #"["object",{"a":"bool"},["b"]]"#,
      #"the optional attribute "b" is not an attribute of the type"#
    ),
    (
      #"["object",{"a":"bool"},[null]]"#,
      #"the optional attribute "" is not an attribute of the type"#
    ),
    (#"["object",1]"#, "an object with the attribute types is required, but the JSON has a number"),
    (
      #"["object",[]]"#, "an object with the attribute types is required, but the JSON has an array"
    ),
    (#"["tuple",{}]"#, "an array with the element types is required, but the JSON has an object"),
    (#"["tuple",true]"#, "an array with the element types is required, but the JSON has a bool"),
    (#"["object",{"a":null}]"#, "invalid type description"),
    (#"["tuple",[null]]"#, "invalid type description"),
    (#"["list",null]"#, "invalid type description"),
    (#"["list",1]"#, "invalid type description"),
    (#"["list",{}]"#, "invalid complex type description"),
    (#"["list","foo"]"#, #"invalid primitive type name "foo""#),
    (#"["list",["foo"]]"#, "invalid complex type kind name"),
    (#"["tuple",[["list","foo"]]]"#, #"invalid primitive type name "foo""#),
    (#"["object",{"a":["list","bool",1]}]"#, "unexpected extra data in type description"),
    (#"["list""#, "unexpected end of JSON input"),
    (#"["list","bool""#, "unexpected end of JSON input"),
    (#"["object",{"a":"bool"}"#, "unexpected end of JSON input"),
    (#"["object",{"a":"bool"},["a"]"#, "unexpected end of JSON input"),
    (#"["map","bool",]"#, "invalid character ',' looking for beginning of value"),
    ("", "unexpected end of JSON input"),
    ("[", "unexpected end of JSON input"),
    (#""x"#, "unexpected end of JSON input"),
    ("null", "invalid type description"),
    ("true", "invalid type description"),
  ]

  @Test("Type JSON errors", arguments: typeJSONErrorCases)
  func typeJSONError(json: String, want: String) {
    #expect {
      try CtyType(json: json.utf8)
    } throws: { error in
      (error as? CtyError)?.message == want
    }
  }

  // The results of go-cty with Go 1.27 for type descriptions that go-cty
  // accepts in more than one form.
  static let typeJSONOtherFormCases: [(String, CtyType)] = [
    (#"["tuple",null]"#, .emptyTuple),
    (#"["object",null]"#, .emptyObject),
    (#"["object",{"a":"bool"},[]]"#, .object(["a": .bool])),
    (#"["object",{"a":"bool"},null]"#, .object(["a": .bool])),
    (#"["object",{"a":"bool"},["a","a"]]"#, .object(["a": .bool], optional: ["a"])),
    (#"["object",{"a":"bool","a":"number"}]"#, .object(["a": .number])),
    (
      #" ["object", {"b":"bool","a":"number"}, ["b"] ] "#,
      .object(["a": .number, "b": .bool], optional: ["b"])
    ),
    (#"["list","bool"]]"#, .list(.bool)),
    (#"["tuple",[]]"#, .emptyTuple),
  ]

  @Test("Type JSON other forms", arguments: typeJSONOtherFormCases)
  func typeJSONOtherForm(json: String, want: CtyType) throws {
    #expect(try CtyType(json: json.utf8) == want)
  }

  @Test func typeJSONCapsule() throws {
    let capsule = CtyType.capsule("x", Int.self)
    let types: [CtyType] = [
      capsule, .list(capsule), .object(["a": capsule]), .tuple([capsule]),
      .list(.object(["a": .tuple([capsule])])),
    ]
    for type in types {
      #expect(throws: CtyError("a capsule type has no JSON form: x")) { try type.jsonEncoded() }
    }
  }

  @Test func typeJSONEscapesNames() throws {
    let type = CtyType.object(["é<": .bool])
    // The encoding escapes `<` as a backslash, then u003c, as go-cty does.
    let want = #"["object",{"é"# + "\\" + #"u003c":"bool"}]"#
    #expect(String(decoding: try type.jsonEncoded(), as: UTF8.self) == want)
  }

  @Test func typeJSONDeeplyNested() throws {
    let depth = 100_000
    var type = CtyType.string
    for level in 0..<depth {
      switch level % 4 {
      case 0: type = .list(type)
      case 1: type = .object(["a": type])
      case 2: type = .tuple([.bool, type])
      default: type = .map(type)
      }
    }
    let json = try type.jsonEncoded()
    #expect(try CtyType(json: json) == type)
  }
}
