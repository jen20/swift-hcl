import Cty
import Testing

@Suite struct CtyJSONSimpleTests {
  static let simpleJSONValueCases: [(CtyValue, String, CtyValue)] = try! [
    (.number(5), "5", .number(5)),
    (.true, "true", .true),
    (.string("hello"), #""hello""#, .string("hello")),
    (.tuple([.string("hello"), .true]), #"["hello",true]"#, .tuple([.string("hello"), .true])),
    (.list([.false, .true]), "[false,true]", .tuple([.false, .true])),
    (.set([.false, .true]), "[false,true]", .tuple([.false, .true])),
    (
      .object(["true": .true, "greet": .string("hello")]), #"{"greet":"hello","true":true}"#,
      .object(["true": .true, "greet": .string("hello")])
    ),
    (
      .map(["true": .true, "false": .false]), #"{"false":false,"true":true}"#,
      .object(["true": .true, "false": .false])
    ),
    // The type is lost in the round trip.
    (.null(.bool), "null", .null(.dynamic)),
  ]

  @Test("TestSimpleJSONValue", arguments: simpleJSONValueCases)
  func simpleJSONValue(input: CtyValue, json: String, want: CtyValue) throws {
    let buf = try input.jsonEncoded()
    #expect(String(decoding: buf, as: UTF8.self) == json)

    let output = try CtyValue(json: buf)
    #expect(output == want)
  }

  @Test func jsonOfATypeRoundTrips() throws {
    let type = CtyType.list(.object(["a": .number]))
    let json = try type.jsonEncoded()
    #expect(String(decoding: json, as: UTF8.self) == #"["list",["object",{"a":"number"}]]"#)
    #expect(try CtyType(json: json) == type)
  }
}
