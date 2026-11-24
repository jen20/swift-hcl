// The implied type of a `Decodable` type comes from what its
// `init(from:)` asks for. An optional has the type of its wrapped type.

import Cty
import Testing

/// A case of TestImpliedType.
private struct ImpliedTypeCase: Sendable, CustomTestStringConvertible {
  /// The ID of the case.
  let name: String
  let implied: @Sendable () throws -> CtyType
  let want: CtyType

  init<T: Decodable & SendableMetatype>(_ name: String, _ type: T.Type, _ want: CtyType) {
    self.name = name
    self.implied = { try CtyType.implied(by: T.self) }
    self.want = want
  }

  var testDescription: String { name }
}

private let impliedTypeCases: [ImpliedTypeCase] = [
  // Primitive types
  ImpliedTypeCase("0", Int.self, .number),
  ImpliedTypeCase("0", Int8.self, .number),
  ImpliedTypeCase("0", Int16.self, .number),
  ImpliedTypeCase("0", Int32.self, .number),
  ImpliedTypeCase("0", Int64.self, .number),
  ImpliedTypeCase("0x0", UInt.self, .number),
  ImpliedTypeCase("0x0", UInt8.self, .number),
  ImpliedTypeCase("0x0", UInt16.self, .number),
  ImpliedTypeCase("0x0", UInt32.self, .number),
  ImpliedTypeCase("0x0", UInt64.self, .number),
  ImpliedTypeCase("0", Float.self, .number),
  ImpliedTypeCase("0", Double.self, .number),
  ImpliedTypeCase("false", Bool.self, .bool),
  ImpliedTypeCase(#""""#, String.self, .string),

  // Collection types
  ImpliedTypeCase("[]int(nil)", [Int].self, .list(.number)),
  ImpliedTypeCase("[][]int(nil)", [[Int]].self, .list(.list(.number))),
  ImpliedTypeCase("map[string]int(nil)", [String: Int].self, .map(.number)),
  ImpliedTypeCase(
    "map[string]map[string]int(nil)", [String: [String: Int]].self, .map(.map(.number))),
  ImpliedTypeCase("map[string][]int(nil)", [String: [Int]].self, .map(.list(.number))),

  // Structs
  ImpliedTypeCase(
    #"testStruct{Name:"", Number:(*int)(nil)}"#, CodableTestStruct.self,
    .object(["name": .string, "number": .number])),

  // Pointers (unwrapped and ignored)
  ImpliedTypeCase("ptrToInt(0)", Int?.self, .number),
  ImpliedTypeCase("ptrToBool(false)", Bool?.self, .bool),
  ImpliedTypeCase(#"ptrToString("")"#, String?.self, .string),
  ImpliedTypeCase(
    #"&testStruct{Name:"", Number:(*int)(nil)}"#, CodableTestStruct?.self,
    .object(["name": .string, "number": .number])),

  // Dynamic
  ImpliedTypeCase("cty.NilVal", CtyValue.self, .dynamic),
]

@Test("TestImpliedType", arguments: impliedTypeCases)
private func testImpliedType(_ test: ImpliedTypeCase) {
  do {
    let got = try test.implied()
    #expect(
      got == test.want,
      "wrong result\ngot:  \(got.debugDescription)\nwant: \(test.want.debugDescription)")
  } catch {
    Issue.record("CtyType.implied threw: \(error)")
  }
}
