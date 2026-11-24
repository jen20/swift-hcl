import Cty
import Testing

/// A case of TestMismatchMessage.
private struct MismatchCase: Sendable, CustomTestStringConvertible {
  let gotType: CtyType
  let wantType: CtyType
  let wantMessage: String

  init(_ gotType: CtyType, _ wantType: CtyType, _ wantMessage: String) {
    self.gotType = gotType
    self.wantType = wantType
    self.wantMessage = wantMessage
  }

  /// The ID of the case.
  var testDescription: String {
    "\(gotType.debugDescription) but want \(wantType.debugDescription)"
  }
}

private let mismatchCases: [MismatchCase] = [
  MismatchCase(
    .bool,
    .number,
    #"number required, but have bool"#
  ),
  MismatchCase(
    .emptyObject,
    .object([
      "foo": .string
    ]),
    #"attribute "foo" is required"#
  ),
  MismatchCase(
    .emptyObject,
    .object([
      "foo": .string,
      "bar": .string,
    ]),
    #"attributes "bar" and "foo" are required"#
  ),
  MismatchCase(
    .emptyObject,
    .object([
      "foo": .string,
      "bar": .string,
      "baz": .string,
    ]),
    #"attributes "bar", "baz", and "foo" are required"#
  ),
  MismatchCase(
    .emptyObject,
    .list(
      .object([
        "foo": .string,
        "bar": .string,
        "baz": .string,
      ])),
    #"list of object required"#
  ),
  MismatchCase(
    .list(.string),
    .list(
      .object([
        "foo": .string
      ])),
    #"incorrect list element type: object required, but have string"#
  ),
  MismatchCase(
    .list(.emptyObject),
    .list(
      .object([
        "foo": .string
      ])),
    #"incorrect list element type: attribute "foo" is required"#
  ),
  MismatchCase(
    .tuple([.emptyObject]),
    .list(
      .object([
        "foo": .string
      ])),
    #"element 0: attribute "foo" is required"#
  ),
  MismatchCase(
    .list(.emptyObject),
    .set(
      .object([
        "foo": .string
      ])),
    #"incorrect set element type: attribute "foo" is required"#
  ),
  MismatchCase(
    .tuple([.emptyObject]),
    .set(
      .object([
        "foo": .string
      ])),
    #"element 0: attribute "foo" is required"#
  ),
  MismatchCase(
    .map(.emptyObject),
    .map(
      .object([
        "foo": .string
      ])),
    #"incorrect map element type: attribute "foo" is required"#
  ),
  MismatchCase(
    .object(["boop": .emptyObject]),
    .map(
      .object([
        "foo": .string
      ])),
    #"element "boop": attribute "foo" is required"#
  ),
  MismatchCase(
    .tuple([.emptyObject, .emptyTuple]),
    .list(.dynamic),
    #"all list elements must have the same type"#
  ),
  MismatchCase(
    .object([
      "foo": .bool,
      "bar": .string,
      "baz": .object([
        "boop": .number
      ]),
    ]),
    .object([
      "foo": .bool,
      "bar": .string,
      "baz": .object([
        "boop": .number,
        "beep": .bool,
      ]),
    ]),
    #"attribute "baz": attribute "beep" is required"#
  ),
]

@Suite struct CtyConvertMismatchMsgTests {
  @Test("TestMismatchMessage", arguments: mismatchCases)
  fileprivate func mismatchMessage(_ test: MismatchCase) {
    #expect(
      test.gotType.conversionFailureReason(to: test.wantType) == test.wantMessage)
  }
}
