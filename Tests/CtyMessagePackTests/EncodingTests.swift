// These tests check the encoded bytes against MessagePack worked out by
// hand to match go-cty, the errors, and nesting deeper than a recursive
// codec can handle.

import Cty
import CtyMessagePack
import Testing

private func mustParseNumber(_ text: String) -> CtyValue {
  // The tests parse only valid numbers.
  try! CtyValue.number(parsing: text)
}

/// The UTF-8 of an ASCII string, for expected bytes.
private func ascii(_ text: String) -> [UInt8] { Array(text.utf8) }

@Suite struct EncodingTests {
  static let encodeCases: [(CtyValue, CtyType, [UInt8])] = try! [
    (.string("hello"), .string, [0xa5] + ascii("hello")),
    (
      .string(String(repeating: "x", count: 32)), .string,
      [0xd9, 0x20] + Array(repeating: 0x78, count: 32)
    ),
    (.null(.string), .string, [0xc0]),
    (.true, .bool, [0xc3]),
    (.false, .bool, [0xc2]),
    (.number(1), .number, [0x01]),
    (.number(-1), .number, [0xff]),
    (.number(-33), .number, [0xd0, 0xdf]),
    (.number(200), .number, [0xcc, 0xc8]),
    (.number(-200), .number, [0xd1, 0xff, 0x38]),
    (.number(70_000), .number, [0xce, 0x00, 0x01, 0x11, 0x70]),
    (
      mustParseNumber("9223372036854775807"), .number,
      [0xcf, 0x7f, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff]
    ),
    (mustParseNumber("-9223372036854775808"), .number, [0xd3, 0x80, 0, 0, 0, 0, 0, 0, 0]),
    // A whole number that is not an Int64 is text, even if a float holds it.
    (mustParseNumber("9223372036854775808"), .number, [0xb3] + ascii("9223372036854775808")),
    (.number(1.5), .number, [0xcb, 0x3f, 0xf8, 0, 0, 0, 0, 0, 0]),
    // 0.8 parsed is not exactly a float, so it is text.
    (mustParseNumber("0.8"), .number, [0xa3] + ascii("0.8")),
    (.positiveInfinity, .number, [0xcb, 0x7f, 0xf0, 0, 0, 0, 0, 0, 0]),
    (.negativeInfinity, .number, [0xcb, 0xff, 0xf0, 0, 0, 0, 0, 0, 0]),
    (.unknown(.string), .string, [0xd4, 0x00, 0x00]),
    (.dynamic, .dynamic, [0xd4, 0x00, 0x00]),
    (CtyValue.unknown(.string).refinedAsNotNull(), .string, [0xc7, 0x03, 0x0c, 0x81, 0x01, 0xc2]),
    (
      CtyValue.unknown(.string).refined { $0.requirePrefix("a-") }, .string,
      [0xc7, 0x05, 0x0c, 0x81, 0x02, 0xa2] + ascii("a-")
    ),
    (
      CtyValue.unknown(.number).refined {
        $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.number(1)))
      },
      .number,
      [0xc7, 0x09, 0x0c, 0x82, 0x03, 0x92, 0x00, 0xc3, 0x04, 0x92, 0x01, 0xc3]
    ),
    (
      CtyValue.unknown(.list(.string)).refined {
        $0.limitLength(to: 1...)
        $0.limitLength(to: ...3)
      }, .list(.string),
      [0xc7, 0x05, 0x0c, 0x82, 0x05, 0x01, 0x06, 0x03]
    ),
    (.list([.string("a"), .null(.string)]), .list(.string), [0x92, 0xa1, 0x61, 0xc0]),
    (.map(["b": .true, "a": .false]), .map(.bool), [0x82, 0xa1, 0x61, 0xc2, 0xa1, 0x62, 0xc3]),
    (
      .object(["b": .true, "a": .number(1)]), .object(["a": .number, "b": .bool]),
      [0x82, 0xa1, 0x61, 0x01, 0xa1, 0x62, 0xc3]
    ),
    (.emptyTuple, .emptyTuple, [0x90]),
    (.null(.dynamic), .dynamic, [0xc0]),
  ]

  @Test(arguments: encodeCases)
  func encode(value: CtyValue, type: CtyType, want: [UInt8]) throws {
    let got = try value.messagePackEncoded(as: type)
    #expect(got == want, "\(value.debugDescription)")
    #expect(try CtyValue(messagePack: got, as: type) == value)
  }

  @Test func encodeConverts() throws {
    // A value that does not conform to the type converts to it.
    #expect(try CtyValue.string("1").messagePackEncoded(as: .number) == [0x01])
    #expect(
      try CtyValue.list([.number(1)]).messagePackEncoded(as: .list(.string)) == [0x91, 0xa1, 0x31])
    #expect(throws: CtyPathError.self) {
      try CtyValue.string("x").messagePackEncoded(as: .number)
    }
  }

  @Test func encodeErrors() throws {
    #expect(throws: CtyPathError.self) {
      try CtyValue.string("x").marked("m").messagePackEncoded(as: .string)
    }
    let list = try CtyValue.list([CtyValue.string("x").marked("m")])
    do {
      _ = try list.messagePackEncoded(as: .list(.string))
      Issue.record("no error")
    } catch {
      #expect(error.path == CtyPath.index(0))
      #expect(error.message == "value has marks, so it cannot be serialized")
    }
    let capsuleType = CtyType.capsule("thing", Int.self)
    do {
      _ = try CtyValue.capsule(capsuleType, 1).messagePackEncoded(as: capsuleType)
      Issue.record("no error")
    } catch {
      #expect(error.message == "capsule types not supported for msgpack encoding")
    }
  }

  static let decodeErrorCases: [([UInt8], CtyType, CtyPath, String)] = [
    ([], .string, [], "unexpected end of MessagePack input"),
    ([0x01], .string, [], "string is required"),
    ([0xa1, 0x61], .bool, [], "bool is required"),
    ([0xc3], .number, [], "number is required"),
    ([0xa1, 0x78], .number, [], "number is required"),
    ([0xc3], .list(.string), [], "a list is required"),
    ([0xc3], .set(.string), [], "a set is required"),
    ([0xc3], .map(.string), [], "a map is required"),
    ([0xc3], .tuple([.string]), [], "a tuple is required"),
    ([0x92, 0xc0, 0xc0], .tuple([.string]), [], "a tuple of length 1 is required"),
    ([0xc3], .object(["a": .string]), [], "an object is required"),
    (
      [0x82, 0xa1, 0x61, 0xc0, 0xa1, 0x62, 0xc0], .object(["a": .string]), [],
      "an object with 1 attributes is required (2 given)"
    ),
    ([0x81, 0x01, 0xc0], .object(["a": .string]), [], "all keys must be strings"),
    ([0x81, 0xa1, 0x62, 0xc0], .object(["a": .string]), .index("b"), "unsupported attribute"),
    ([0x92, 0xa1, 0x61, 0x01], .list(.string), .index(1), "string is required"),
    ([0x81, 0xa1, 0x6b, 0xc3], .map(.string), .index("k"), "string is required"),
    ([0xd5, 0x01, 0x00, 0x00], .string, [], "unsupported extension type 0x01 with len 2"),
    (
      [0xc7, 0x02, 0x0c, 0xc3, 0xc3], .string, [],
      "failed to decode msgpack extension body: not a map"
    ),
    (
      [0xc7, 0x03, 0x0c, 0x81, 0x03, 0xc3], .string, [],
      "failed to decode msgpack extension body: numeric bound refinement for non-number type"
    ),
    (
      [0xc7, 0x03, 0x0c, 0x81, 0x05, 0x01], .string, [],
      "failed to decode msgpack extension body: length lower bound refinement for non-collection type"
    ),
    (
      [0xc7, 0x03, 0x0c, 0x81, 0x02, 0xa0], .number, [],
      "failed to decode msgpack extension body: string prefix refinement for non-string type"
    ),
    (
      [0xc7, 0x04, 0x0c, 0x81, 0x02, 0xa1, 0xff], .string, [],
      "failed to decode msgpack extension body: string prefix refinement is not valid UTF-8"
    ),
    (
      [0x93, 0xc0, 0xc0, 0xc0], .dynamic, [],
      "dynamic value array must have exactly two elements"
    ),
  ]

  @Test(arguments: decodeErrorCases)
  func decodeErrors(input: [UInt8], type: CtyType, path: CtyPath, message: String) {
    do {
      let value = try CtyValue(messagePack: input, as: type)
      Issue.record("no error, got \(value.debugDescription)")
    } catch {
      #expect(error.path == path)
      #expect(error.message == message)
    }
  }

  @Test func decodeUnknowns() throws {
    // An unknown value of the dynamic pseudo-type has no refinements.
    #expect(
      try CtyValue(messagePack: [0xc7, 0x03, 0x0c, 0x81, 0x01, 0xc2], as: .dynamic)
        == .dynamic)
    // A one-byte extension of any type is a plain unknown value.
    #expect(try CtyValue(messagePack: [0xd4, 0x07, 0x00], as: .bool) == .unknown(.bool))
    // Unknown refinement keys are ignored.
    // The value is refined with nothing, which is not raw equal to a
    // plain unknown value.
    #expect(
      try CtyValue(messagePack: [0xc7, 0x03, 0x0c, 0x81, 0x09, 0xc2], as: .bool)
        == CtyValue.unknown(.bool).refined { _ in })
  }

  @Test func decodeNumbers() throws {
    #expect(
      try CtyValue(
        messagePack: [0xcf, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff], as: .number)
        == .number(UInt64.max))
    #expect(try CtyValue(messagePack: [0xca, 0x3f, 0xc0, 0x00, 0x00], as: .number) == .number(1.5))
    #expect(try CtyValue(messagePack: [0xc4, 0x02] + ascii("12"), as: .number) == .number(12))
  }

  // Encode and decode work on values nested deeper than a
  // recursive codec can handle.
  @Test func deeplyNestedValues() throws {
    let depth = 100_000
    var value = CtyValue.string("deep")
    var type = CtyType.string
    // A set hashes its elements, which takes time in the depth, so only
    // the innermost levels are sets.
    for i in 0..<depth {
      switch i < 3 ? 4 : i % 4 {
      case 0:
        value = try .list([value])
        type = .list(type)
      case 1:
        value = .object(["a": value])
        type = .object(["a": type])
      case 2:
        value = try .map(["k": value])
        type = .map(type)
      case 3:
        value = .tuple([value])
        type = .tuple([type])
      default:
        value = try .set([value])
        type = .set(type)
      }
    }
    let encoded = try value.messagePackEncoded(as: type)
    #expect(try CtyValue(messagePack: encoded, as: type) == value)

    // An error deep inside has the whole path.
    var bad = [UInt8](repeating: 0x91, count: depth)
    bad.append(0x01)
    var badType = CtyType.string
    for _ in 0..<depth { badType = .list(badType) }
    do {
      _ = try CtyValue(messagePack: bad, as: badType)
      Issue.record("no error")
    } catch {
      #expect(error.path.count == depth)
      #expect(error.message == "string is required")
    }
  }

  // Elements of the dynamic pseudo-type decode with their own types. A
  // collection cannot hold elements of two types.
  @Test(arguments: [
    (CtyType.list(.dynamic), "list"),
    (.set(.dynamic), "set"),
  ])
  func decodeInconsistentElementTypes(type: CtyType, kind: String) throws {
    let encoded = try CtyValue.tuple([.string("a"), .number(1)]).messagePackEncoded(
      as: .tuple([.dynamic, .dynamic]))
    do {
      let value = try CtyValue(messagePack: encoded, as: type)
      Issue.record("no error, got \(value.debugDescription)")
    } catch {
      #expect(error.path == [])
      #expect(
        error.message == "inconsistent \(kind) element types (string then number)")
    }
  }

  @Test func decodeInconsistentMapElementTypes() throws {
    let encoded = try CtyValue.object(["a": .string("a"), "b": .number(1)]).messagePackEncoded(
      as: .object(["a": .dynamic, "b": .dynamic]))
    do {
      let value = try CtyValue(messagePack: encoded, as: .map(.dynamic))
      Issue.record("no error, got \(value.debugDescription)")
    } catch {
      #expect(error.path == [])
      #expect(error.message == "inconsistent map element types (string then number)")
    }
  }

  // Empty collections decode with the element type they are decoded as.
  @Test(arguments: [
    (CtyType.list(.string), CtyValue.emptyList(of: .string)),
    (.set(.string), .emptySet(of: .string)),
    (.list(.dynamic), .emptyList(of: .dynamic)),
    (.set(.dynamic), .emptySet(of: .dynamic)),
  ])
  func decodeEmptyCollections(type: CtyType, expected: CtyValue) throws {
    #expect(try CtyValue(messagePack: [0x90], as: type) == expected)
  }

  @Test(arguments: [
    (CtyType.map(.string), CtyValue.emptyMap(of: .string)),
    (.map(.dynamic), .emptyMap(of: .dynamic)),
  ])
  func decodeEmptyMaps(type: CtyType, expected: CtyValue) throws {
    #expect(try CtyValue(messagePack: [0x80], as: type) == expected)
  }

  // A value of a deeply nested type, encoded as the dynamic
  // pseudo-type, carries the JSON of its type, which is as deep.
  @Test func deeplyNestedDynamicValue() throws {
    let depth = 100_000
    var value = CtyValue.true
    for _ in 0..<depth {
      value = try .list([value])
    }
    let encoded = try value.messagePackEncoded(as: .dynamic)
    #expect(try CtyValue(messagePack: encoded, as: .dynamic) == value)
  }
}
