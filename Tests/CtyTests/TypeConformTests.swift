import Cty
import Testing

@Suite struct TypeConformTests {
  static let cases: [(receiver: CtyType, given: CtyType, conforms: Bool)] = [
    (.number, .number, true),
    (.number, .string, false),
    (.number, .dynamic, true),
    (.dynamic, .dynamic, true),
    (.dynamic, .number, false),
    (.list(.number), .list(.number), true),
    (.list(.number), .map(.number), false),
    (.list(.number), .list(.dynamic), true),
    (.list(.number), .list(.string), false),
    (.map(.number), .map(.number), true),
    (.map(.number), .set(.number), false),
    (.list(.number), .map(.dynamic), false),
    (.map(.number), .map(.dynamic), true),
    (.map(.number), .map(.string), false),
    (.set(.number), .set(.number), true),
    (.set(.number), .list(.number), false),
    (.set(.number), .list(.dynamic), false),
    (.set(.number), .set(.dynamic), true),
    (.set(.number), .set(.string), false),
    (.emptyObject, .emptyObject, true),
    (.emptyObject, .object(["name": .string]), false),
    (.object(["name": .string]), .emptyObject, false),
    (.object(["name": .string]), .object(["name": .string]), true),
    (.object(["name": .string]), .object(["gnome": .string]), false),
    (.object(["name": .number]), .object(["name": .string]), false),
    (.object(["name": .number]), .object(["name": .string, "number": .number]), false),
    (.object(["name": .number], optional: ["name"]), .object(["name": .number]), true),
    // "optionalness" of attributes is only considered under conversion, not for conformance
    (.object(["name": .number], optional: ["name"]), .emptyObject, false),
    (.emptyTuple, .emptyTuple, true),
    (.emptyTuple, .tuple([.string]), false),
    (.emptyTuple, .tuple([.string]), false),
    (.tuple([.string]), .tuple([.string]), true),
    (.tuple([.string]), .tuple([.number]), false),
    (.tuple([.string, .number]), .tuple([.string, .number]), true),
    (.tuple([.string]), .tuple([.string, .number]), false),
    (.tuple([.string, .number]), .tuple([.string]), false),
  ]

  @Test("TestTypeTestConformance", arguments: cases)
  func typeTestConformance(test: (receiver: CtyType, given: CtyType, conforms: Bool)) {
    let errors = test.receiver.conformanceErrors(to: test.given)
    if test.conforms {
      #expect(errors.isEmpty, "unexpected errors: \(errors)")
    } else {
      #expect(!errors.isEmpty, "expected errors, but got none")
    }
  }

  // The messages of the errors, which are those of go-cty.
  @Test(arguments: [
    (CtyType.number, CtyType.string, ["string required, but received number"]),
    (
      .object(["a": .string]), .object(["b": .string]),
      [#"unsupported attribute "a""#, #"missing required attribute "b""#]
    ),
    (.tuple([.string]), .emptyTuple, ["0 elements are required, but got 1"]),
    (
      .list(.object(["a": .number])), .list(.object(["a": .bool])),
      ["bool required, but received number"]
    ),
  ])
  func conformanceMessages(receiver: CtyType, given: CtyType, messages: [String]) {
    #expect(receiver.conformanceErrors(to: given).map(\.message) == messages)
  }

  // The paths of the errors, as go-cty gives them.
  @Test(arguments: [
    (CtyType.number, CtyType.string, [CtyPath()]),
    (.object(["a": .string]), .object(["b": .string]), [CtyPath(), CtyPath()]),
    (
      .object(["a": .tuple([.list(.map(.set(.number)))])]),
      .object(["a": .tuple([.list(.map(.set(.string)))])]),
      [
        CtyPath.attribute("a").appendingIndex(0).appendingIndex(.unknown(.number)).appendingIndex(
          .unknown(.string)
        )
        .appendingIndex(.unknown(.number))
      ]
    ),
    (
      .object(["a": .number, "b": .list(.bool), "c": .string]),
      .object(["a": .string, "b": .list(.string), "c": .bool]),
      [.attribute("a"), CtyPath.attribute("b").appendingIndex(.unknown(.number)), .attribute("c")]
    ),
  ])
  func conformancePaths(receiver: CtyType, given: CtyType, paths: [CtyPath]) {
    #expect(receiver.conformanceErrors(to: given).map(\.path) == paths)
  }
}
