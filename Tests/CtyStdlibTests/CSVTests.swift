import Cty
import CtyStdlib
import Testing

private let csvTest = """
  "name","size","type"
  "foo","100","tiny"
  "bar","","huge"
  "baz","50","weedy"

  """

private struct CSVDecodeCase: Sendable, CustomTestStringConvertible {
  let input: CtyValue
  let want: CtyValue
  let error: String?

  init(_ input: CtyValue, _ want: CtyValue, error: String? = nil) {
    self.input = input
    self.want = want
    self.error = error
  }

  var testDescription: String { "CSVDecode(\(input.debugDescription))" }
}

private func row(_ name: String, _ size: String, _ type: String) -> CtyValue {
  .object(["name": .string(name), "size": .string(size), "type": .string(type)])
}

@Test(
  "TestCSVDecode",
  arguments: try [
    CSVDecodeCase(
      .string(csvTest),
      .list([row("foo", "100", "tiny"), row("bar", "", "huge"), row("baz", "50", "weedy")])),
    CSVDecodeCase(
      .string(#""just","header","line""#),
      .emptyList(of: .object(["just": .string, "header": .string, "line": .string]))),
    CSVDecodeCase(.string(""), .dynamic, error: "missing header line"),
    CSVDecodeCase(.string("not csv at all"), .emptyList(of: .object(["not csv at all": .string]))),
    CSVDecodeCase(
      .string(#"invalid"thing""#), .dynamic,
      error: #"CSV parse error on line 1: bare " in non-quoted-field"#),
    // The type needs the value.
    CSVDecodeCase(.unknown(.string), .dynamic),
    CSVDecodeCase(.dynamic, .dynamic),
    CSVDecodeCase(.true, .dynamic, error: "string required, but received bool"),
    CSVDecodeCase(.null(.string), .dynamic, error: "argument must not be null"),
  ])
private func csvDecode(_ test: CSVDecodeCase) {
  expectResultOrMessage(test.want, error: test.error) {
    try CtyFunction.csvDecode(test.input)
  }
}
