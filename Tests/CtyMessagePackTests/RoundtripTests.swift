import Cty
import CtyMessagePack
import Testing

private func mustParseNumber(_ text: String) -> CtyValue {
  // The tests parse only valid numbers.
  try! CtyValue.number(parsing: text)
}

@Suite struct RoundtripTests {
  static let roundTripCases: [(CtyValue, CtyType)] = try! [
    (.string("hello"), .string),
    (.string(""), .string),
    (.null(.string), .string),
    (.unknown(.string), .string),
    (CtyValue.unknown(.string).refinedAsNotNull(), .string),
    (CtyValue.unknown(.string).refined { $0.requirePrefix("foo-") }, .string),
    (
      CtyValue.unknown(.string).refined {
        $0.excludeNull()
        $0.requirePrefix("foo-")
      }, .string
    ),
    (.true, .bool),
    (.false, .bool),
    (.null(.bool), .bool),
    (.unknown(.bool), .bool),
    (CtyValue.unknown(.bool).refinedAsNotNull(), .bool),

    (.number(1), .number),
    (.number(1.5), .number),
    (
      mustParseNumber(
        "9999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999999"
      ), .number
    ),
    (mustParseNumber("9223372036854775807"), .number),
    (mustParseNumber("9223372036854775808"), .number),
    (mustParseNumber("9223372036854775809"), .number),
    (mustParseNumber("18446744073709551616"), .number),
    // 0.8 has no exact binary representation.
    (mustParseNumber("0.8"), .number),
    (.positiveInfinity, .number),
    (.negativeInfinity, .number),
    (.unknown(.number), .number),
    (CtyValue.unknown(.number).refinedAsNotNull(), .number),
    (
      CtyValue.unknown(.number).refined { $0.limitNumber(from: .inclusive(.zero)) },
      .number
    ),
    (
      CtyValue.unknown(.number).refined { $0.limitNumber(from: .exclusive(.zero)) },
      .number
    ),
    (
      CtyValue.unknown(.number).refined { $0.limitNumber(to: .inclusive(.zero)) },
      .number
    ),
    (
      CtyValue.unknown(.number).refined { $0.limitNumber(to: .exclusive(.zero)) },
      .number
    ),
    (
      CtyValue.unknown(.number).refined {
        $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.number(1)))
      }, .number
    ),

    (.list([.string("hello")]), .list(.string)),
    (.list([.unknown(.string)]), .list(.string)),
    (.list([.null(.string)]), .list(.string)),
    (.null(.list(.string)), .list(.string)),
    (.emptyList(of: .string), .list(.string)),
    (.unknown(.list(.string)), .list(.string)),
    (CtyValue.unknown(.list(.string)).refinedAsNotNull(), .list(.string)),
    (
      CtyValue.unknown(.list(.string)).refined { $0.limitLength(to: 1...) },
      .list(.string)
    ),
    (
      CtyValue.unknown(.list(.string)).refined { $0.limitLength(to: ...1) },
      .list(.string)
    ),
    (
      CtyValue.unknown(.list(.string)).refined {
        $0.limitLength(to: 1...)
        $0.limitLength(to: ...2)
      }, .list(.string)
    ),
    // This refinement collapses to a known 2-element list with unknown
    // elements.
    (
      CtyValue.unknown(.list(.string)).refined {
        $0.limitLength(to: 2...)
        $0.limitLength(to: ...2)
      }, .list(.string)
    ),
    (
      CtyValue.unknown(.list(.string)).refined {
        $0.limitLength(to: ...1)
        $0.excludeNull()
      },
      .list(.string)
    ),

    (.set([.string("hello")]), .set(.string)),
    (.set([.unknown(.string)]), .set(.string)),
    (.set([.null(.string)]), .set(.string)),
    (.emptySet(of: .string), .set(.string)),

    (.map(["greeting": .string("hello")]), .map(.string)),
    (.map(["greeting": .unknown(.string)]), .map(.string)),
    (.map(["greeting": .null(.string)]), .map(.string)),
    (.emptyMap(of: .string), .map(.string)),

    (.tuple([.string("hello")]), .tuple([.string])),
    (.tuple([.unknown(.string)]), .tuple([.string])),
    (.tuple([.null(.string)]), .tuple([.string])),
    (.emptyTuple, .emptyTuple),

    (.object(["greeting": .string("hello")]), .object(["greeting": .string])),
    (.object(["greeting": .unknown(.string)]), .object(["greeting": .string])),
    (.object(["greeting": .null(.string)]), .object(["greeting": .string])),
    (.object(["a": .null(.string), "b": .null(.string)]), .object(["a": .string, "b": .string])),
    (
      .object(["a": .unknown(.string), "b": .unknown(.string)]),
      .object(["a": .string, "b": .string])
    ),
    (.emptyObject, .emptyObject),

    (.null(.string), .dynamic),
    (.dynamic, .dynamic),
    (.list([.string("hello")]), .list(.dynamic)),
    (.list([.null(.string)]), .list(.dynamic)),
    (.list([.dynamic]), .list(.dynamic)),
  ]

  @Test("TestRoundTrip", arguments: roundTripCases)
  func roundTrip(value: CtyValue, type: CtyType) throws {
    let encoded = try value.messagePackEncoded(as: type)
    let got = try CtyValue(messagePack: encoded, as: type)
    #expect(
      got == value,
      "value did not round-trip\ninput:  \(value.debugDescription)\nresult: \(got.debugDescription)"
    )
  }

  static let roundTripFromStringCases: [(String, CtyType)] = [
    ("0", .number),
    ("1", .number),
    ("-1", .number),
    ("9223372036854775807", .number),
    ("9223372036854775808", .number),
    ("9223372036854775809", .number),
    ("18446744073709551616", .number),
    ("-9223372036854775807", .number),
    ("-9223372036854775808", .number),
    ("-9223372036854775809", .number),
    ("-18446744073709551616", .number),
    ("true", .bool),
    ("false", .bool),
  ]

  @Test("TestRoundTrip_fromString", arguments: roundTripFromStringCases)
  func roundTripFromString(text: String, type: CtyType) throws {
    let stringValue = CtyValue.string(text)
    let original = try stringValue.converted(to: type)

    // First make sure that the conversion works without MessagePack,
    // so that a bug in the conversion is not blamed on MessagePack.
    let stringGot = try original.converted(to: .string)
    try #require(
      stringGot == stringValue,
      "value did not round-trip to string even without msgpack\ninput:  \(text)\nresult: \(stringGot.debugDescription)"
    )

    let encoded = try original.messagePackEncoded(as: type)
    let got = try CtyValue(messagePack: encoded, as: type)
    #expect(
      got == original,
      "value did not round-trip\ninput:  \(text)\nresult: \(got.debugDescription)"
    )
    #expect(try got.converted(to: .string) == stringValue)
  }

  static let truncatesStringPrefixRefinementCases: [(CtyValue, CtyType, CtyValue)] = [
    (
      CtyValue.unknown(.string).refined { $0.requirePrefix(String(repeating: "a", count: 1024)) },
      .string,
      CtyValue.unknown(.string).refined { $0.requirePrefix(String(repeating: "a", count: 255)) }
    ),
    (
      CtyValue.unknown(.string).refined {
        $0.excludeNull()
        $0.requirePrefix(String(repeating: "b", count: 1024))
      },
      .string,
      CtyValue.unknown(.string).refined {
        $0.excludeNull()
        $0.requirePrefix(String(repeating: "b", count: 255))
      }
    ),
    (
      CtyValue.unknown(.string).refined {
        $0.requirePrefix(String(repeating: "c", count: 255) + "-")
      },
      .string,
      CtyValue.unknown(.string).refined {
        $0.requirePrefix(String(repeating: "c", count: 255) + "-")
      }
    ),
    (
      CtyValue.unknown(.string).refined {
        $0.requirePrefix(String(repeating: "d", count: 255) + "🤷🤷")
      },
      .string,
      CtyValue.unknown(.string).refined { $0.requirePrefix(String(repeating: "d", count: 255)) }
    ),
  ]

  @Test func decodeMatchesAttributeNamesByScalars() throws {
    // The decoder compares the bytes of a key with the attribute names,
    // which are in NFC. A key in NFD is not the attribute, though Swift
    // String == finds them equal.
    let type = CtyType.object(["\u{E9}": .string])
    let nfc: [UInt8] = [0x81, 0xA2, 0xC3, 0xA9, 0xA1, 0x78]
    #expect(try CtyValue(messagePack: nfc, as: type) == .object(["\u{E9}": .string("x")]))
    let nfd: [UInt8] = [0x81, 0xA3, 0x65, 0xCC, 0x81, 0xA1, 0x78]
    #expect(throws: CtyPathError.self) { try CtyValue(messagePack: nfd, as: type) }
  }

  @Test(
    "TestRoundTrip_truncatesStringPrefixRefinement", arguments: truncatesStringPrefixRefinementCases
  )
  func roundTripTruncatesStringPrefixRefinement(
    value: CtyValue, type: CtyType, roundTripValue: CtyValue
  ) throws {
    let encoded = try value.messagePackEncoded(as: type)
    let got = try CtyValue(messagePack: encoded, as: type)
    #expect(
      got == roundTripValue,
      "unexpected value after round-trip\ninput:  \(value.debugDescription)\nexpect: \(roundTripValue.debugDescription)\nresult: \(got.debugDescription)"
    )
  }

  /// The encoder does not write these inputs, so the bytes are by hand.
  @Test(
    arguments: [
      ([0x90], .tuple([.string])),
      ([0x80], .object(["a": .string])),
      // {"a": "x", "a": "y"}
      (
        [0x82, 0xA1, 0x61, 0xA1, 0x78, 0xA1, 0x61, 0xA1, 0x79],
        .object(["a": .string, "b": .string])
      ),
    ] as [([UInt8], CtyType)])
  func rejectsAValueOfAnotherStructuralType(bytes: [UInt8], type: CtyType) {
    #expect(throws: CtyPathError.self) { try CtyValue(messagePack: bytes, as: type) }
  }
}
