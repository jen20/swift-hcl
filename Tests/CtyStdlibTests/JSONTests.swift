import Cty
import CtyStdlib
import Testing

private let unknownString = CtyValue.unknown(.string).refinedAsNotNull()

private func unknownString(prefix: String) -> CtyValue {
  CtyValue.unknown(.string).refined {
    $0.excludeNull()
    $0.requirePrefix(exactly: prefix)
  }
}

private func unknownString(fullPrefix prefix: String) -> CtyValue {
  CtyValue.unknown(.string).refined { $0.requirePrefix(exactly: prefix) }
}

// This does not test all possible inputs, because the functions of
// CtyJSON have tests of their own. It checks that the function accepts all
// reasonable values.
private let jsonEncodeCases = try! namedCases(
  "TestJSONEncode/",
  [
    Unary(.number(15), .string("15")),
    Unary(.string("hello"), .string(#""hello""#)),
    Unary(.true, .string("true")),
    Unary(.emptyList(of: .number), .string("[]")),
    Unary(.list([.true, .false]), .string("[true,false]")),
    Unary(.object(["true": .true, "false": .false]), .string(#"{"false":false,"true":true}"#)),
    Unary(.unknown(.number), unknownString),
    Unary(.object(["dunno": .unknown(.bool), "false": .false]), unknownString(prefix: "{")),
    Unary(.list([.unknown(.string)]), unknownString(prefix: "[")),
    // The prefix can't be refined, because the input might be null.
    Unary(.unknown(.string), unknownString),
    Unary(CtyValue.unknown(.string).refinedAsNotNull(), unknownString(prefix: #"""#)),
    Unary(.unknown(.number), unknownString),
    Unary(.unknown(.bool), unknownString),
    Unary(.dynamic, unknownString),
    Unary(.null(.string), .string("null")),
  ]
) { "JSONEncode(\($0.input.debugDescription))" }

@Test("TestJSONEncode", arguments: jsonEncodeCases)
func jsonEncode(_ named: NamedCase<Unary>) {
  expectResult(named.test.want) { try CtyFunction.jsonEncode(named.test.input) }
}

private struct JSONDecodeCase: Sendable, CustomTestStringConvertible {
  let input: CtyValue
  let want: CtyValue
  let error: String?

  init(_ input: CtyValue, _ want: CtyValue, error: String? = nil) {
    self.input = input
    self.want = want
    self.error = error
  }

  var testDescription: String { "JSONDecode(\(input.debugDescription))" }
}

@Test(
  "TestJSONDecode",
  arguments: [
    JSONDecodeCase(.string("15"), .number(15)),
    JSONDecodeCase(.string(#""hello""#), .string("hello")),
    JSONDecodeCase(.string("true"), .true),
    JSONDecodeCase(.string("[]"), .emptyTuple),
    JSONDecodeCase(.string("[true,false]"), .tuple([.true, .false])),
    JSONDecodeCase(
      .string(#"{"false":false,"true":true}"#), .object(["true": .true, "false": .false])),
    // The type needs the value.
    JSONDecodeCase(.unknown(.string), .dynamic),
    // These types are deduced from the refinement.
    JSONDecodeCase(unknownString(fullPrefix: "1"), .unknown(.number)),
    JSONDecodeCase(unknownString(fullPrefix: "-"), .unknown(.number)),
    JSONDecodeCase(unknownString(fullPrefix: "."), .unknown(.number)),
    JSONDecodeCase(unknownString(fullPrefix: "t"), .unknown(.bool)),
    JSONDecodeCase(unknownString(fullPrefix: "f"), .unknown(.bool)),
    JSONDecodeCase(unknownString(fullPrefix: #""blurt"#), .unknown(.string)),
    // The type can't be deduced, but the syntax is potentially valid.
    JSONDecodeCase(unknownString(fullPrefix: "{"), .dynamic),
    JSONDecodeCase(unknownString(fullPrefix: "["), .dynamic),
    JSONDecodeCase(.dynamic, .dynamic),
    JSONDecodeCase(CtyValue.string("true").marked(CtyMark(1)), CtyValue.true.marked(CtyMark(1))),
    JSONDecodeCase(
      .string("aaaa"), .dynamic, error: "invalid character 'a' looking for beginning of value"),
    // The "n" looked like the start of "null".
    JSONDecodeCase(
      .string("nope"), .dynamic, error: "invalid character 'o' in literal null (expecting 'u')"),
    // The error is deduced from the refinement, though the value is
    // unknown.
    JSONDecodeCase(
      unknownString(fullPrefix: "a"), .dynamic,
      error: "a JSON document cannot begin with the character 'a'"),
  ])
private func jsonDecode(_ test: JSONDecodeCase) {
  expectResultOrMessage(test.want, error: test.error) {
    try CtyFunction.jsonDecode(test.input)
  }
}
