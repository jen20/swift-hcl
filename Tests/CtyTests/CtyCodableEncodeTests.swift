// Tests of the conversion of `Encodable` values to cty values.

import Cty
import Foundation
import Testing

/// A case of TestIn.
private struct InCase: Sendable, CustomTestStringConvertible {
  /// The ID of the case: the value, then the type.
  let name: String
  let encode: @Sendable (CtyType) throws -> CtyValue
  let type: CtyType
  let want: CtyValue

  init<T: Encodable & Sendable>(_ name: String, _ value: T, _ type: CtyType, _ want: CtyValue) {
    self.name = "\(name) into \(type.debugDescription)"
    self.encode = { try CtyValueEncoder().encode(value, as: $0) }
    self.type = type
    self.want = want
  }

  var testDescription: String { name }
}

/// An element that is a string or an int.
enum CodableScalar: Codable, Equatable, Sendable {
  case string(String)
  case int(Int)

  init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    if let int = try? container.decode(Int.self) {
      self = .int(int)
    } else {
      self = .string(try container.decode(String.self))
    }
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .string(let string): try container.encode(string)
    case .int(let int): try container.encode(int)
    }
  }
}

struct CodableEmpty: Codable, Equatable, Sendable {}

private struct CodableIgnored: Encodable, Sendable {
  var ignored = 1
}

private struct CodableNameNumber: Encodable, Sendable {
  var name: String
  var number: Int
}

private struct CodableNameOnly: Encodable, Sendable {
  var name: String
  var number: Int

  private enum CodingKeys: String, CodingKey {
    case name
  }
}

struct CodableTupleStruct: Codable, Equatable, Sendable {
  var name: String
  var number: Int

  enum CodingKeys: Int, CodingKey {
    case name
    case number
  }
}

final class CodableCapsuleNative: Codable, Sendable {
  let name: String

  init(name: String) {
    self.name = name
  }
}

let codableCapsuleType1 = CtyType.capsule("capsule type 1", CodableCapsuleNative.self)

private let capsuleANative = CodableCapsuleNative(name: "capsuleA")

private let inCases: [InCase] = try! [
  // Bool
  InCase("true", true, .bool, .true),
  InCase("(*bool)(nil)", Bool?.none, .bool, .null(.bool)),
  InCase("ptrToBool(true)", Bool?.some(true), .bool, .true),

  // String
  InCase(#""hello""#, "hello", .string, .string("hello")),
  InCase("ptrToString(\"hello\")", String?.some("hello"), .string, .string("hello")),
  InCase(
    "ptrToPtrToString(\"hello\")", String??.some(.some("hello")), .string, .string("hello")),
  InCase("(*string)(nil)", String?.none, .string, .null(.string)),
  InCase("<nil>", CtyValue?.none, .string, .null(.string)),
  InCase("(*bool)(nil)", Bool?.none, .string, .null(.string)),

  // Number
  InCase("1", Int(1), .number, .number(1)),
  InCase("1", Int8(1), .number, .number(1)),
  InCase("1", Int16(1), .number, .number(1)),
  InCase("1", Int32(1), .number, .number(1)),
  InCase("1", Int64(1), .number, .number(1)),
  InCase("0x1", UInt(1), .number, .number(1)),
  InCase("0x1", UInt8(1), .number, .number(1)),
  InCase("0x1", UInt16(1), .number, .number(1)),
  InCase("0x1", UInt32(1), .number, .number(1)),
  InCase("0x1", UInt64(1), .number, .number(1)),
  InCase("1.5", Float(1.5), .number, .number(1.5)),
  InCase("1.5", Double(1.5), .number, .number(1.5)),
  InCase("big.NewFloat(1.5)", Decimal(string: "1.5")!, .number, .number(1.5)),
  InCase("big.NewInt(5)", Decimal(5), .number, .number(5)),
  InCase("(*int)(nil)", Int?.none, .number, .null(.number)),

  // Lists
  InCase("[]int{}", [Int](), .list(.number), .emptyList(of: .number)),
  InCase("[]int{1, 2}", [1, 2], .list(.number), .list([.number(1), .number(2)])),
  InCase("&[]int{1, 2}", [Int]?.some([1, 2]), .list(.number), .list([.number(1), .number(2)])),
  InCase("[]int(nil)", [Int]?.none, .list(.number), .null(.list(.number))),
  InCase("(*[]int)(nil)", [Int]??.none, .list(.number), .null(.list(.number))),
  InCase("[]int{}", [Int](), .set(.number), .emptySet(of: .number)),

  // Sets
  InCase("[]int{1, 2}", [1, 2], .set(.number), .set([.number(1), .number(2)])),
  InCase("[]int{2, 2}", [2, 2], .set(.number), .set([.number(2)])),
  InCase("&[]int{1, 2}", [Int]?.some([1, 2]), .set(.number), .set([.number(1), .number(2)])),
  InCase("[]int(nil)", [Int]?.none, .set(.number), .null(.set(.number))),
  InCase("(*[]int)(nil)", [Int]??.none, .set(.number), .null(.set(.number))),
  InCase("set.NewSet(...)", Set<Int>(), .set(.number), .emptySet(of: .number)),
  InCase(
    "set.NewSetFromSlice(..., []any{1, 2})", Set([1, 2]), .set(.number),
    .set([.number(1), .number(2)])),

  // Maps
  InCase("map[string]int{}", [String: Int](), .map(.number), .emptyMap(of: .number)),
  InCase(
    #"map[string]int{"one":1, "two":2}"#, ["one": 1, "two": 2], .map(.number),
    .map(["one": .number(1), "two": .number(2)])),

  // Objects
  InCase("struct {}{}", CodableEmpty(), .emptyObject, .emptyObject),
  InCase("struct { Ignored int }{Ignored:1}", CodableIgnored(), .emptyObject, .emptyObject),
  InCase(
    "struct {}{}", CodableEmpty(), .object(["name": .string]),
    .object(["name": .null(.string)])),
  InCase(
    #"struct { Name string "cty:\"name\""; Number int "cty:\"number\"" }{Name:"Steven", Number:1}"#,
    CodableNameNumber(name: "Steven", number: 1), .object(["name": .string, "number": .number]),
    .object(["name": .string("Steven"), "number": .number(1)])),
  InCase(
    #"struct { Name string "cty:\"name\""; Number int }{Name:"Steven", Number:1}"#,
    CodableNameOnly(name: "Steven", number: 1), .object(["name": .string, "number": .number]),
    .object(["name": .string("Steven"), "number": .null(.number)])),
  InCase(
    #"map[string]interface {}{"name":"Steven", "number":1}"#,
    ["name": CodableScalar.string("Steven"), "number": .int(1)],
    .object(["name": .string, "number": .number]),
    .object(["name": .string("Steven"), "number": .number(1)])),
  InCase(
    #"map[string]interface {}{"number":1}"#, ["number": CodableScalar.int(1)],
    .object(["name": .string, "number": .number]),
    .object(["name": .null(.string), "number": .number(1)])),

  // Tuples
  InCase("[]interface {}{}", [CodableScalar](), .emptyTuple, .emptyTuple),
  InCase("struct {}{}", CodableEmpty(), .emptyTuple, .emptyTuple),
  InCase(
    #"testTupleStruct{Name:"Stephen", Number:23}"#,
    CodableTupleStruct(name: "Stephen", number: 23), .tuple([.string, .number]),
    .tuple([.string("Stephen"), .number(23)])),
  InCase(
    "[]interface {}{1, 2, 3}", [CodableScalar.int(1), .int(2), .int(3)],
    .tuple([.number, .number, .number]), .tuple([.number(1), .number(2), .number(3)])),
  InCase(
    #"[]interface {}{1, "hello", 3}"#, [CodableScalar.int(1), .string("hello"), .int(3)],
    .tuple([.number, .string, .number]),
    .tuple([.number(1), .string("hello"), .number(3)])),
  InCase("[]interface {}(nil)", [CodableScalar]?.none, .tuple([.number]), .null(.tuple([.number]))),

  // Capsules
  InCase(
    #"&capsuleType1Native{name:"capsuleA"}"#, capsuleANative, codableCapsuleType1,
    .capsule(codableCapsuleType1, capsuleANative)),

  // Dynamic
  InCase("cty.NumberIntVal(2)", CtyValue.number(2), .dynamic, .number(2)),
  InCase(
    "[]cty.Value{cty.NumberIntVal(2)}", [CtyValue.number(2)], .list(.dynamic),
    .list([.number(2)])),
  InCase(
    #"map[string]cty.Value{"number":cty.NumberIntVal(2)}"#, ["number": CtyValue.number(2)],
    .map(.dynamic), .map(["number": .number(2)])),

  // Passthrough
  InCase("cty.NumberIntVal(2)", CtyValue.number(2), .number, .number(2)),
  InCase(#"cty.StringVal("hi")"#, CtyValue.string("hi"), .string, .string("hi")),
]

@Test("TestIn", arguments: inCases)
private func testIn(_ test: InCase) {
  do {
    let got = try test.encode(test.type)
    #expect(
      got == test.want,
      "wrong result\ngot:  \(got.debugDescription)\nwant: \(test.want.debugDescription)")
  } catch {
    Issue.record("CtyValueEncoder.encode threw: \(error)")
  }
}

@Test func nanHasAnEncodingErrorPath() throws {
  func check<T: Encodable>(_ nan: T) {
    #expect {
      try CtyValueEncoder().encode([nan], as: .list(.number))
    } throws: { error in
      (error as? CtyPathError)?.path == .index(0)
    }
  }
  check(Double.nan)
  check(Float.nan)
  check(Decimal.nan)
  let infinity = try CtyValueEncoder().encode(Double.infinity, as: .number)
  #expect(infinity == .positiveInfinity)
}
