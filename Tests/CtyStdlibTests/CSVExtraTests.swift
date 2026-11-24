// Tests of csvdecode and of the CSV reader. Each wanted result is that of
// go-cty v1.19.0 with Go 1.27.

import Cty
import CtyStdlib
import Testing

private func row(_ attributes: KeyValuePairs<String, String>) -> CtyValue {
  .object(Dictionary(uniqueKeysWithValues: attributes.map { ($0, CtyValue.string($1)) }))
}

@Test func csvDecodeReadsQuotesLineEndsAndEmptyLines() throws {
  #expect(
    try CtyFunction.csvDecode(.string("a,b\r\n1,2\r\n\r\n3,\"x\"\"y\"\r"))
      == .list([row(["a": "1", "b": "2"]), row(["a": "3", "b": "x\"y"])]))
  #expect(
    try CtyFunction.csvDecode(.string("\n\na,b\n"))
      == .emptyList(of: .object(["a": .string, "b": .string])))
  #expect(
    try CtyFunction.csvDecode(.string("a\n\"x\ny\nz\"\n")) == .list([row(["a": "x\ny\nz"])]))
  #expect(try CtyFunction.csvDecode(.string("a,b\n,")) == .list([row(["a": "", "b": ""])]))
}

@Test func csvDecodeErrors() {
  #expect(
    errorMessage { try CtyFunction.csvDecode(.string("a,b\n1\n")) }
      == "CSV parse error on line 2: wrong number of fields")
  #expect(
    errorMessage { try CtyFunction.csvDecode(.string("a,a\n")) } == #"duplicate column name "a""#)
  #expect(
    errorMessage { try CtyFunction.csvDecode(.string("a,b\n\"x\ny\",\"z\"q\n")) }
      == #"CSV parse error on line 3: extraneous or missing " in quoted-field"#)
  #expect(
    errorMessage { try CtyFunction.csvDecode(.string("a\n\"b")) }
      == #"CSV parse error on line 2: extraneous or missing " in quoted-field"#)
  #expect(
    errorMessage { try CtyFunction.csvDecode(.string("a\n\"b\"c")) }
      == #"CSV parse error on line 2: extraneous or missing " in quoted-field"#)
}
