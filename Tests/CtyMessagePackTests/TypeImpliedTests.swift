import Cty
import CtyMessagePack
import Testing

/// The bytes of the input of a case.
private func bytes(_ values: UInt8...) -> [UInt8] { values }

/// The name of a case: the input in lower-case hex.
private func hex(_ bytes: [UInt8]) -> String {
  bytes.map {
    String($0, radix: 16).count == 1 ? "0" + String($0, radix: 16) : String($0, radix: 16)
  }
  .joined()
}

@Suite struct TypeImpliedTests {
  static let impliedTypeCases: [([UInt8], CtyType)] = [
    (bytes(0xc0), .dynamic),
    (bytes(0x01), .number),  // positive fixnum
    (bytes(0xff), .number),  // negative fixnum
    (bytes(0xcc, 0x04), .number),  // uint8
    (bytes(0xcd, 0x00, 0x04), .number),  // uint16
    (bytes(0xce, 0x00, 0x04, 0x02, 0x01), .number),  // uint32
    (bytes(0xcf, 0x00, 0x04, 0x02, 0x01, 0x00, 0x04, 0x02, 0x01), .number),  // uint64
    (bytes(0xd0, 0x04), .number),  // int8
    (bytes(0xd1, 0x00, 0x04), .number),  // int16
    (bytes(0xd2, 0x00, 0x04, 0x02, 0x01), .number),  // int32
    (bytes(0xd3, 0x00, 0x04, 0x02, 0x01, 0x00, 0x04, 0x02, 0x01), .number),  // int64
    (bytes(0xca, 0x01, 0x01, 0x01, 0x01), .number),  // float32
    (bytes(0xcb, 0x01, 0x01, 0x01, 0x01, 0x01, 0x01, 0x01, 0x01), .number),  // float64
    (bytes(0xd4, 0x00, 0x00), .dynamic),  // fixext1 (unknown value)
    (bytes(0xd5, 0x00, 0x00, 0x00), .dynamic),  // fixext2 (unknown value)
    (bytes(0xa0), .string),  // fixstr (length zero)
    (bytes(0xa1, 0xff), .string),  // fixstr (length one)
    (bytes(0xd9, 0x00), .string),  // str8 (length zero)
    (bytes(0xd9, 0x01, 0xff), .string),  // str8 (length one)
    (bytes(0xda, 0x00, 0x00), .string),  // str16 (length zero)
    (bytes(0xda, 0x00, 0x01, 0xff), .string),  // str16 (length one)
    (bytes(0xdb, 0x00, 0x00, 0x00, 0x00), .string),  // str32 (length zero)
    (bytes(0xdb, 0x00, 0x00, 0x00, 0x01, 0xff), .string),  // str32 (length one)
    (bytes(0xc2), .bool),  // false
    (bytes(0xc3), .bool),  // true
    (bytes(0x90), .emptyTuple),  // fixarray (length zero)
    (bytes(0x91, 0xa0), .tuple([.string])),  // fixarray (length one, element is empty string)
    (bytes(0xdc, 0x00, 0x00), .emptyTuple),  // array16 (length zero)
    (bytes(0xdc, 0x00, 0x01, 0xc2), .tuple([.bool])),  // array16 (length one, element is bool)
    (bytes(0xdd, 0x00, 0x00, 0x00, 0x00), .emptyTuple),  // array32 (length zero)
    // array32 (length one, element is bool)
    (bytes(0xdd, 0x00, 0x00, 0x00, 0x01, 0xc2), .tuple([.bool])),
    (bytes(0x80), .emptyObject),  // fixmap (length zero)
    (bytes(0x81, 0xa1, 0x61, 0xc2), .object(["a": .bool])),  // fixmap (length one, "a" => bool)
    (bytes(0xde, 0x00, 0x00), .emptyObject),  // map16 (length zero)
    // map16 (length one, "a" => bool)
    (bytes(0xde, 0x00, 0x01, 0xa1, 0x61, 0xc2), .object(["a": .bool])),
    (bytes(0xdf, 0x00, 0x00, 0x00, 0x00), .emptyObject),  // map32 (length zero)
    // map32 (length one, "a" => bool)
    (bytes(0xdf, 0x00, 0x00, 0x00, 0x01, 0xa1, 0x61, 0xc2), .object(["a": .bool])),
  ]

  @Test("TestImpliedType", arguments: impliedTypeCases)
  func impliedType(input: [UInt8], want: CtyType) throws {
    let got = try CtyType.implied(byMessagePack: input)
    #expect(
      got == want,
      "wrong type\ninput: \(hex(input))\ngot:   \(got.debugDescription)\nwant:  \(want.debugDescription)"
    )
  }

  // The errors for input that is not one
  // whole msgpack value.
  @Test func impliedTypeErrors() {
    #expect(throws: CtyError("extra bytes after msgpack value")) {
      try CtyType.implied(byMessagePack: bytes(0xc2, 0xc2))
    }
    #expect(throws: CtyError("unexpected end of MessagePack input")) {
      try CtyType.implied(byMessagePack: bytes())
    }
    #expect(throws: CtyError("unexpected end of MessagePack input")) {
      try CtyType.implied(byMessagePack: bytes(0x91))
    }
    #expect(throws: CtyError("unexpected end of MessagePack input")) {
      try CtyType.implied(byMessagePack: bytes(0xcd, 0x00))
    }
    #expect(throws: CtyError("unsupported msgpack code 0xc4")) {
      try CtyType.implied(byMessagePack: bytes(0xc4, 0x00))
    }
  }

  // The implied type of a value nested deeper than a
  // recursive decoder can handle.
  @Test func deeplyNestedImpliedType() throws {
    let depth = 100_000
    var input: [UInt8] = []
    for i in 0..<depth {
      input += i % 2 == 0 ? [0x91] : [0x81, 0xa1, 0x61]
    }
    input.append(0xc3)
    var want = CtyType.bool
    for i in (0..<depth).reversed() {
      want = i % 2 == 0 ? .tuple([want]) : .object(["a": want])
    }
    #expect(try CtyType.implied(byMessagePack: input) == want)
  }
}
