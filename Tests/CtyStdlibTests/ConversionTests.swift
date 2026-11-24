import Cty
import CtyStdlib
import Testing

private struct ToCase: Sendable, CustomTestStringConvertible {
  let value: CtyValue
  let targetType: CtyType
  let want: CtyValue
  let error: String?

  init(_ value: CtyValue, _ targetType: CtyType, _ want: CtyValue, _ error: String? = nil) {
    self.value = value
    self.targetType = targetType
    self.want = want
    self.error = error
  }

  var testDescription: String {
    "to \(targetType.friendlyNameForConstraint)(\(value.debugDescription))"
  }
}

@Test(
  "TestTo",
  arguments: try [
    ToCase(.string("a"), .string, .string("a")),
    ToCase(.unknown(.string), .string, .unknown(.string)),
    ToCase(.null(.string), .string, .null(.string)),
    ToCase(.true, .string, .string("true")),
    ToCase(
      .string("a"), .bool, .dynamic,
      #"cannot convert "a" to bool; only the strings "true" or "false" are allowed"#),
    ToCase(
      .string("a"), .number, .dynamic,
      #"cannot convert "a" to number; given string must be a decimal representation of a number"#
    ),
    ToCase(.null(.string), .number, .null(.number)),
    ToCase(.null(.dynamic), .number, .null(.number)),
    ToCase(.unknown(.bool), .string, .unknown(.string)),
    // The conversion is optimistic.
    ToCase(.unknown(.string), .bool, .unknown(.bool)),
    ToCase(
      .tuple([.string("hello"), .true]), .list(.string),
      .list([.string("hello"), .string("true")])),
    ToCase(
      .tuple([.string("hello"), .true]), .set(.string), .set([.string("hello"), .string("true")])),
    ToCase(
      .object(["foo": .string("hello"), "bar": .true]), .map(.string),
      .map(["foo": .string("hello"), "bar": .string("true")])),
    ToCase(.emptyTuple, .string, .dynamic, "cannot convert tuple to string"),
    ToCase(.unknown(.emptyTuple), .string, .dynamic, "cannot convert tuple to string"),
    ToCase(
      .emptyObject, .object(["foo": .string]), .dynamic,
      #"incompatible object type for conversion: attribute "foo" is required"#),
  ])
private func to(_ test: ToCase) {
  expectResultOrMessage(test.want, error: test.error) {
    try CtyFunction.converting(to: test.targetType).call([test.value])
  }
}
