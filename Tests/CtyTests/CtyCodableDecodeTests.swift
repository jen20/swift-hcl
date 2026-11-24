// Tests of decoding to `Decodable` types. A null list or map decodes to
// `nil` of an optional array or dictionary.

import Cty
import Foundation
import Testing

/// A case of TestOut.
private struct OutCase: Sendable, CustomTestStringConvertible {
  /// The ID of the case: the value, then the name of the target type.
  let name: String
  let value: CtyValue
  /// Decodes the value and checks the result.
  let check: @Sendable (CtyValue) throws -> Void

  init<T: Decodable & Equatable & Sendable>(
    _ value: CtyValue, _ targetType: String, _ want: T
  ) {
    self.name = "\(value.debugDescription) into \(targetType)"
    self.value = value
    self.check = { value in
      let got = try CtyValueDecoder().decode(T.self, from: value)
      #expect(got == want, "wrong result\ngot:  \(got)\nwant: \(want)")
    }
  }

  init<T: Decodable & Sendable>(
    _ value: CtyValue, _ targetType: String, _ type: T.Type, check: @escaping @Sendable (T) -> Void
  ) {
    self.name = "\(value.debugDescription) into \(targetType)"
    self.value = value
    self.check = { value in check(try CtyValueDecoder().decode(T.self, from: value)) }
  }

  var testDescription: String { name }
}

struct CodableTestStruct: Codable, Equatable, Sendable {
  var name: String
  var number: Int?
}

/// A struct native type for a capsule, which the capsule copies.
struct CodableCapsuleStructNative: Codable, Equatable, Sendable {
  var name: String
}

private let capsuleStructType = CtyType.capsule("capsule struct", CodableCapsuleStructNative.self)
private let capsuleANative = CodableCapsuleNative(name: "capsuleA")

private let outCases: [OutCase] = try! [
  // Bool
  OutCase(.true, "bool", true),
  OutCase(.false, "bool", false),
  OutCase(.true, "*bool", Bool?.some(true)),
  OutCase(.null(.bool), "*bool", Bool?.none),

  // String
  OutCase(.string("hello"), "string", "hello"),
  OutCase(.string(""), "string", ""),
  OutCase(.string("hello"), "*string", String?.some("hello")),
  OutCase(.null(.string), "*string", String?.none),

  // Number
  OutCase(.number(5), "int", Int(5)),
  OutCase(.number(5), "int8", Int8(5)),
  OutCase(.number(5), "int16", Int16(5)),
  OutCase(.number(5), "int32", Int32(5)),
  OutCase(.number(5), "int64", Int64(5)),
  OutCase(.number(5), "uint", UInt(5)),
  OutCase(.number(5), "uint8", UInt8(5)),
  OutCase(.number(5), "uint16", UInt16(5)),
  OutCase(.number(5), "uint32", UInt32(5)),
  OutCase(.number(5), "uint64", UInt64(5)),
  OutCase(.number(1.5), "float32", Float(1.5)),
  OutCase(.number(1.5), "float64", Double(1.5)),
  OutCase(.number(1.5), "*big.Float", Decimal(string: "1.5")!),
  OutCase(.number(5), "*big.Int", Decimal(5)),

  // Lists
  OutCase(.emptyList(of: .number), "[]int", [Int]()),
  OutCase(.list([.number(1), .number(5)]), "[]int", [1, 5]),
  OutCase(.null(.list(.number)), "[]int", [Int]?.none),

  // Maps
  OutCase(.emptyMap(of: .number), "map[string]int", [String: Int]()),
  OutCase(
    .map(["one": .number(1), "five": .number(5)]), "map[string]int", ["one": 1, "five": 5]),
  OutCase(.null(.map(.number)), "map[string]int", [String: Int]?.none),

  // Sets
  OutCase(.emptySet(of: .number), "[]int", [Int]()),
  OutCase(.set([.number(1), .number(5)]), "[]int", [1, 5]),

  // Objects
  OutCase(.emptyObject, "struct {}", CodableEmpty()),
  OutCase(
    .object(["name": .string("Stephen")]), "testStruct",
    CodableTestStruct(name: "Stephen", number: nil)),
  OutCase(
    .object(["name": .string("Stephen"), "number": .number(12)]), "testStruct",
    CodableTestStruct(name: "Stephen", number: 12)),

  // Tuples
  OutCase(.emptyTuple, "struct {}", CodableEmpty()),
  OutCase(
    .tuple([.string("Stephen"), .number(5)]), "testTupleStruct",
    CodableTupleStruct(name: "Stephen", number: 5)),

  // Capsules
  OutCase(
    .capsule(capsuleStructType, CodableCapsuleStructNative(name: "capsuleA")),
    "capsuleType1Native", CodableCapsuleStructNative(name: "capsuleA")),
  OutCase(
    .capsule(codableCapsuleType1, capsuleANative), "*capsuleType1Native",
    CodableCapsuleNative.self
  ) { got in
    // It should recover the original object.
    #expect(got === capsuleANative)
  },

  // Passthrough
  OutCase(.number(2), "cty.Value", CtyValue.number(2)),
  OutCase(.unknown(.bool), "cty.Value", CtyValue.unknown(.bool)),
  OutCase(.null(.bool), "cty.Value", CtyValue.null(.bool)),
  OutCase(.dynamic, "cty.Value", CtyValue.dynamic),
  OutCase(.null(.dynamic), "cty.Value", CtyValue.null(.dynamic)),
]

@Test("TestOut", arguments: outCases)
private func testOut(_ test: OutCase) {
  do {
    try test.check(test.value)
  } catch {
    Issue.record("CtyValueDecoder.decode threw: \(error)")
  }
}
