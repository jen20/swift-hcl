import Cty
import CtyStdlib
import Foundation
import Testing

private func bytes(_ text: String) -> CtyValue {
  CtyCapsule.bytes(Data(text.utf8))
}

private func buffer(_ value: CtyValue) -> Data {
  value.encapsulatedValue as! Data
}

@Test(
  "TestBytesLen",
  arguments: namedCases(
    "TestBytesLen/",
    [Unary(bytes(""), .number(0)), Unary(bytes("a"), .number(1)), Unary(bytes("abc"), .number(3))]
  ) { $0.input.debugDescription })
func bytesLen(_ named: NamedCase<Unary>) {
  expectResult(named.test.want) { try CtyFunction.bytesLength(named.test.input) }
}

private struct BytesSliceCase: Sendable {
  let input: CtyValue
  let offset: Int
  let length: Int
  let want: String
}

@Test(
  "TestBytesSlice",
  arguments: namedCases(
    "TestBytesSlice/",
    [
      BytesSliceCase(input: bytes(""), offset: 0, length: 0, want: ""),
      BytesSliceCase(input: bytes("a"), offset: 0, length: 1, want: "a"),
      BytesSliceCase(input: bytes("abc"), offset: 0, length: 2, want: "ab"),
      BytesSliceCase(input: bytes("abc"), offset: 1, length: 2, want: "bc"),
      BytesSliceCase(input: bytes("abc"), offset: 0, length: 3, want: "abc"),
    ]
  ) { $0.input.debugDescription })
private func bytesSlice(_ named: NamedCase<BytesSliceCase>) throws {
  let test = named.test
  let got = try CtyFunction.bytesSlice(test.input, .number(test.offset), .number(test.length))
  #expect(buffer(got) == Data(test.want.utf8))
}

@Test func bytesDescription() {
  #expect(bytes("abc").description == "bytes(61 62 63)")
  #expect(bytes("").description == "bytes()")
  #expect(CtyCapsule.bytes.type.description == "bytes")
}

@Test func bytesSliceErrors() {
  let abc = bytes("abc")
  #expect(
    errorMessage { try CtyFunction.bytesSlice(abc, .number(2), .number(2)) }
      == "offset 2 + length 2 is greater than total buffer length 3")
  #expect(
    errorMessage { try CtyFunction.bytesSlice(abc, .number(4), .number(0)) }
      == "offset 4 is greater than total buffer length 3")
  #expect(
    errorMessage { try CtyFunction.bytesSlice(abc, .number(-1), .number(0)) }
      == "offset and length must be non-negative")
}

@Test func bytesEncodeAsBase64InJSON() throws {
  #expect(try CtyFunction.jsonEncode(bytes("abc")) == .string(#""YWJj""#))
}
