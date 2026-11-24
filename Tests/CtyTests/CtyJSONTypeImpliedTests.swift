import Cty
import Testing

@Suite struct CtyJSONTypeImpliedTests {
  static let impliedTypeCases: [(String, CtyType)] = [
    ("null", .dynamic),
    ("1", .number),
    ("1.2222222222222222222222222222222222", .number),
    ("999999999999999999999999999999999999999999999999999999999999", .number),
    (#""""#, .string),
    (#""hello""#, .string),
    ("true", .bool),
    ("false", .bool),
    ("{}", .emptyObject),
    (#"{"true": true}"#, .object(["true": .bool])),
    (
      #"{"true": true, "name": "Ermintrude", "null": null}"#,
      .object(["true": .bool, "name": .string, "null": .dynamic])
    ),
    ("[]", .emptyTuple),
    ("[true, 1.2, null]", .tuple([.bool, .number, .dynamic])),
    (
      "[[true], [1.2], [null]]",
      .tuple([.tuple([.bool]), .tuple([.number]), .tuple([.dynamic])])
    ),
    (
      #"[{"true": true}, {"name": "Ermintrude"}, {"null": null}]"#,
      .tuple([
        .object(["true": .bool]), .object(["name": .string]),
        .object(["null": .dynamic]),
      ])
    ),
    (#"{"a": "hello", "a": "world"}"#, .object(["a": .string])),
  ]

  @Test("TestImpliedType", arguments: impliedTypeCases)
  func impliedType(input: String, want: CtyType) throws {
    let got = try CtyType.implied(byJSON: input.utf8)
    #expect(got == want)
  }

  // The last message is the one of Go 1.27. Go 1.26 and before give
  // "invalid character 't'" and more.
  static let impliedTypeErrorCases: [(String, String)] = [
    (#"{"a": "hello", "a": true}"#, #"duplicate "a" property in JSON object"#),
    ("{}boop", "extraneous data after JSON object"),
    ("[!]", "invalid character '!' looking for beginning of value"),
    ("[}", "invalid character '}' looking for beginning of value"),
    ("{true: null}", "object member name must be a string"),
  ]

  @Test("TestImpliedTypeErrors", arguments: impliedTypeErrorCases)
  func impliedTypeErrors(input: String, wantError: String) {
    #expect(throws: CtyError(wantError)) { try CtyType.implied(byJSON: input.utf8) }
  }

  // More results of Go 1.27.
  static let moreErrorCases: [(String, String)] = [
    ("", "unexpected end of JSON input"),
    (" ", "unexpected end of JSON input"),
    ("[", "unexpected end of JSON input"),
    ("[1,", "unexpected end of JSON input"),
    (#"{"a""#, "unexpected end of JSON input"),
    (#"{"a":"#, "unexpected end of JSON input"),
    ("[1 ", "unexpected end of JSON input"),
    ("tru", "unexpected end of JSON input"),
    (#""abc"#, "unexpected end of JSON input"),
    ("1.", "unexpected end of JSON input"),
    ("-", "unexpected end of JSON input"),
    (#"{"a"#, "unexpected end of JSON input"),
    ("01", "extraneous data after JSON object"),
    ("1 2", "extraneous data after JSON object"),
    (#"{"a":1}{"b":2}"#, "extraneous data after JSON object"),
    (#"{"a":1,}"#, "invalid character ',' looking for beginning of value"),
    ("[1,,2]", "invalid character ',' looking for beginning of value"),
    ("{,}", "invalid character ',' looking for beginning of value"),
    ("[1 2]", "invalid character '2' after array element"),
    ("[1:2]", "invalid character ':' after array element"),
    ("[1}", "invalid character '}' after array element"),
    (#"{"a" 1}"#, "invalid character '1' after object key"),
    (#"{"a",1}"#, "invalid character ',' after object key"),
    (#"{"a":1 "b":2}"#, #"invalid character '"' after object key:value pair"#),
    (#"{"a":1]"#, "invalid character ']' after object key:value pair"),
    (#"{"a":}"#, "missing value after object key"),
    ("{]", "invalid character ']' looking for beginning of value"),
    ("tx", "invalid character 'x' in literal true (expecting 'r')"),
    ("nulx", "invalid character 'x' in literal null (expecting 'l')"),
    ("1.x", "invalid character 'x' in numeric literal"),
    ("-x", "invalid character 'x' in numeric literal"),
    ("+1", "invalid character '+' looking for beginning of value"),
    ("\"a\t\"", #"invalid character '\t' in string"#),
    ("\u{FEFF}1", "invalid character '" + "\\" + "ufeff' looking for beginning of value"),
  ]

  @Test("Implied type errors", arguments: moreErrorCases)
  func moreErrors(input: String, wantError: String) {
    #expect(throws: CtyError(wantError)) { try CtyType.implied(byJSON: input.utf8) }
  }

  @Test func impliedTypeAcceptsTrailingCloser() throws {
    // The parse stops at a closing delimiter after the value, as in go-cty.
    #expect(try CtyType.implied(byJSON: "[1]]".utf8) == .tuple([.number]))
    #expect(try CtyType.implied(byJSON: "{}}".utf8) == .emptyObject)
  }

  @Test func impliedTypeInvalidByte() {
    #expect(throws: CtyError(#"invalid character '\xff' looking for beginning of value"#)) {
      try CtyType.implied(byJSON: [0xFF])
    }
  }

  @Test func impliedTypeDeeplyNested() throws {
    let depth = 100_000
    let json =
      String(repeating: #"[{"a":"#, count: depth) + "1" + String(repeating: "}]", count: depth)
    var want = CtyType.number
    for _ in 0..<depth { want = .tuple([.object(["a": want])]) }
    #expect(try CtyType.implied(byJSON: json.utf8) == want)
  }
}
