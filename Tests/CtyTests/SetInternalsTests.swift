import Testing

// Internal declarations used: CtyValue.setHashBytesAndMarks and
// SetRules, because the tests check them directly.
@testable import Cty

private final class Encapsulated: Sendable {
  let name: String

  init(_ name: String) {
    self.name = name
  }
}

@Suite struct SetInternalsTests {
  private static let typeWithHash = CtyType.capsule(
    "with hash function", Encapsulated.self,
    operations: CtyCapsuleOperations(
      rawEquals: { a, b in (a as! Encapsulated).name == (b as! Encapsulated).name },
      hashKey: { ($0 as! Encapsulated).name }
    ))
  private static let typeWithoutHash = CtyType.capsule(
    "without hash function", Encapsulated.self,
    operations: CtyCapsuleOperations(rawEquals: { a, b in
      (a as! Encapsulated).name == (b as! Encapsulated).name
    }))

  // The names are the IDs of the cases, in the `%#v` form of the values.
  static let hashBytesCases: [(String, CtyValue, String)] = try! [
    ("cty.UnknownVal(cty.Number)", .unknown(.number), "?"),
    ("cty.UnknownVal(cty.String)", .unknown(.string), "?"),
    ("cty.NullVal(cty.Number)", .null(.number), "~"),
    ("cty.NullVal(cty.String)", .null(.string), "~"),
    ("cty.DynamicVal", .dynamic, "?"),
    ("cty.NumberIntVal(12)", .number(12.0), "12"),
    (#"cty.StringVal("")"#, .string(""), #""""#),
    (#"cty.StringVal("pizza")"#, .string("pizza"), #""pizza""#),
    ("cty.True", .true, "T"),
    ("cty.False", .false, "F"),
    ("cty.ListValEmpty(cty.Bool)", .emptyList(of: .bool), "[]"),
    ("cty.ListValEmpty(cty.DynamicPseudoType)", .emptyList(of: .dynamic), "[]"),
    ("cty.ListVal([]cty.Value{cty.True, cty.False})", .list([.true, .false]), "[T;F;]"),
    ("cty.ListVal([]cty.Value{cty.UnknownVal(cty.Bool)})", .list([.unknown(.bool)]), "[?;]"),
    (
      "cty.ListVal([]cty.Value{cty.ListValEmpty(cty.Bool)})", .list([.emptyList(of: .bool)]),
      "[[];]"
    ),
    ("cty.MapValEmpty(cty.Bool)", .emptyMap(of: .bool), "{}"),
    (
      #"cty.MapVal(map[string]cty.Value{"false":cty.False, "true":cty.True})"#,
      .map(["true": .true, "false": .false]), #"{"false":F;"true":T;}"#
    ),
    (
      #"cty.MapVal(map[string]cty.Value{"dynamic":cty.DynamicVal, "true":cty.True, "unknown":cty.UnknownVal(cty.Bool)})"#,
      .map(["true": .true, "unknown": .unknown(.bool), "dynamic": .dynamic]),
      #"{"dynamic":?;"true":T;"unknown":?;}"#
    ),
    ("cty.SetValEmpty(cty.Bool)", .emptySet(of: .bool), "[]"),
    ("cty.SetVal([]cty.Value{cty.False, cty.True})", .set([.true, .true, .false]), "[F;T;]"),
    (
      "cty.SetVal([]cty.Value{cty.UnknownVal(cty.Bool), cty.UnknownVal(cty.Bool)})",
      // Unknowns are never equal, so a set can have more than one.
      .set([.unknown(.bool), .unknown(.bool)]), "[?;?;]"
    ),
    ("cty.EmptyObjectVal", .emptyObject, "<>"),
    (
      #"cty.ObjectVal(map[string]cty.Value{"age":cty.NumberIntVal(54), "name":cty.StringVal("ermintrude")})"#,
      .object(["name": .string("ermintrude"), "age": .number(54.0)]),
      #"<54;"ermintrude";>"#
    ),
    ("cty.EmptyTupleVal", .emptyTuple, "<>"),
    (
      #"cty.TupleVal([]cty.Value{cty.StringVal("ermintrude"), cty.NumberIntVal(54)})"#,
      .tuple([.string("ermintrude"), .number(54.0)]), #"<"ermintrude";54;>"#
    ),
    // The guillemets tell the hash of a capsule value from the hash of a
    // string, and a known value without a hash function from an unknown
    // value.
    (
      #"cty.CapsuleVal(cty.CapsuleWithOps("with hash function"), "boop")"#,
      .capsule(typeWithHash, Encapsulated("boop")), #"«"boop"»"#
    ),
    (
      #"cty.CapsuleVal(cty.CapsuleWithOps("without hash function"), "boop")"#,
      .capsule(typeWithoutHash, Encapsulated("boop")), "«?»"
    ),
  ]

  @Test("TestSetHashBytes", arguments: hashBytesCases)
  func setHashBytes(name: String, value: CtyValue, want: String) {
    let (bytes, marks) = value.setHashBytesAndMarks
    #expect(String(decoding: bytes, as: UTF8.self) == want)
    #expect(marks.isEmpty)
  }

  static let markedHashBytesCases: [(String, CtyValue, String, CtyValueMarks)] = [
    (
      #"cty.StringVal("pizza").Mark(1)"#, CtyValue.string("pizza").marked(1), #""pizza""#,
      CtyValueMarks(1)
    ),
    (
      #"cty.ObjectVal(map[string]cty.Value{"age":cty.NumberIntVal(54).Mark(2), "name":cty.StringVal("ermintrude").Mark(1)})"#,
      .object([
        "name": CtyValue.string("ermintrude").marked(1), "age": CtyValue.number(54.0).marked(2),
      ]),
      #"<54;"ermintrude";>"#, CtyValueMarks(1, 2)
    ),
  ]

  // The marked cases, which also give marks.
  @Test("TestSetHashBytes", arguments: markedHashBytesCases)
  func setHashBytesMarked(name: String, value: CtyValue, want: String, wantMarks: CtyValueMarks) {
    let (bytes, marks) = value.setHashBytesAndMarks
    #expect(String(decoding: bytes, as: UTF8.self) == want)
    #expect(marks == wantMarks)
  }

  static let orderCases: [(String, CtyValue, CtyValue, Bool)] = try! [
    // Strings sort lexicographically (this is a compatibility constraint)
    (#"cty.StringVal("a") < cty.StringVal("b")"#, .string("a"), .string("b"), true),
    (#"cty.StringVal("b") < cty.StringVal("a")"#, .string("b"), .string("a"), false),
    (#"cty.UnknownVal(cty.String) < cty.StringVal("a")"#, .unknown(.string), .string("a"), false),
    (#"cty.StringVal("a") < cty.UnknownVal(cty.String)"#, .string("a"), .unknown(.string), true),

    // Numbers sort numerically (this is a compatibility constraint)
    ("cty.NumberIntVal(0) < cty.NumberIntVal(1)", .zero, .number(1), true),
    ("cty.NumberIntVal(1) < cty.NumberIntVal(0)", .number(1), .zero, false),

    // Booleans sort false before true (this is a compatibility constraint)
    ("cty.False < cty.True", .false, .true, true),
    ("cty.True < cty.False", .true, .false, false),

    // Unknown and Null values push to the end of a sort (this is a
    // compatibility constraint)
    (
      "cty.UnknownVal(cty.String) < cty.UnknownVal(cty.String)", .unknown(.string),
      .unknown(.string), false  // no defined ordering
    ),
    (#"cty.NullVal(cty.String) < cty.StringVal("a")"#, .null(.string), .string("a"), false),
    (#"cty.StringVal("a") < cty.NullVal(cty.String)"#, .string("a"), .null(.string), true),
    (
      "cty.UnknownVal(cty.String) < cty.NullVal(cty.String)", .unknown(.string), .null(.string),
      true
    ),
    (
      "cty.NullVal(cty.String) < cty.UnknownVal(cty.String)", .null(.string), .unknown(.string),
      false
    ),

    // All other types just use an arbitrary fallback sort. These results
    // are _not_ compatibility constraints but we are testing them here to
    // verify that the result is consistent between runs for a specific
    // version of cty.
    (
      #"cty.ListValEmpty(cty.String) < cty.ListVal([]cty.Value{cty.StringVal("boop")})"#,
      .emptyList(of: .string), .list([.string("boop")]), false
    ),
    (
      #"cty.ListVal([]cty.Value{cty.StringVal("boop")}) < cty.ListValEmpty(cty.String)"#,
      .list([.string("boop")]), .emptyList(of: .string), true
    ),
    (
      #"cty.SetValEmpty(cty.String) < cty.SetVal([]cty.Value{cty.StringVal("boop")})"#,
      .emptySet(of: .string), .set([.string("boop")]), false
    ),
    (
      #"cty.SetVal([]cty.Value{cty.StringVal("boop")}) < cty.SetValEmpty(cty.String)"#,
      .set([.string("boop")]), .emptySet(of: .string), true
    ),
    (
      #"cty.MapValEmpty(cty.String) < cty.MapVal(map[string]cty.Value{"blah":cty.StringVal("boop")})"#,
      .emptyMap(of: .string), .map(["blah": .string("boop")]), false
    ),
    (
      #"cty.MapVal(map[string]cty.Value{"blah":cty.StringVal("boop")}) < cty.MapValEmpty(cty.String)"#,
      .map(["blah": .string("boop")]), .emptyMap(of: .string), true
    ),
  ]

  @Test("TestSetOrder", arguments: orderCases)
  func setOrder(name: String, a: CtyValue, b: CtyValue, want: Bool) {
    // Both values are assumed to have the same type.
    let rules = SetRules(type: a.type)
    #expect(rules.less(a.storage, b.storage) == want)
  }

  static let sameRulesCases: [(CtyType, CtyType, Bool)] = [
    (.emptyObject, .dynamic, false),
    (.emptyObject, .emptyObject, true),
    (.string, .string, true),
    (.object(["a": .string]), .object(["a": .string]), true),
    (.object(["a": .string]), .object(["a": .bool]), false),
  ]

  @Test("TestSetRulesSameRules", arguments: sameRulesCases)
  func setRulesSameRules(a: CtyType, b: CtyType, want: Bool) {
    #expect(SetRules(type: a).sameRules(SetRules(type: b)) == want)
  }

  // The hash is the CRC-32 of the hash bytes, as in go-cty. The
  // expected values are those of go-cty.
  @Test func hashIsTheChecksumOfTheHashBytes() {
    #expect(CtyValue.true.checksum == 0xBE04_7A60)
    #expect(CtyValue.string("pizza").checksum == 0xAE2C_594A)
  }

  // The hash bytes quote a string in the form of Go %q, which escapes the
  // characters that it does not print, and give 10 digits of a number.
  // The expected values are those of go-cty.
  @Test func hashBytesUseTheReferenceFormatting() {
    let string = CtyValue.string(
      "a\"b\\c\n\u{7F}\u{2028}\u{E9}\u{1F600}\u{301}\u{AD}\u{FEFF}\u{378}")
    #expect(
      String(decoding: string.setHashBytes, as: UTF8.self)
        == "\"a\\\"b\\\\c\\n\\x7f\\u2028\u{E9}\u{1F600}\u{301}\\u00ad\\ufeff\\u0378\"")
    #expect(
      String(decoding: CtyValue.number(1_234_567_890_123 as Int64).setHashBytes, as: UTF8.self)
        == "1.23456789e+12")
  }

  // Unknown values in values.
  @Test func whollyKnown() throws {
    #expect(try !CtyValue.list([.unknown(.string)]).isWhollyKnown)
    #expect(try CtyValue.list([.unknown(.string)]).hasWhollyKnownType)
    #expect(try !CtyValue.list([.dynamic]).hasWhollyKnownType)
    #expect(!CtyValue.unknown(.list(.dynamic)).hasWhollyKnownType)
    #expect(CtyValue.unknown(.list(.string)).hasWhollyKnownType)
    #expect(
      try CtyValue.set([.unknown(.string), .string("a")]).contains(.string("b"))
        == .unknown(.bool).refinedAsNotNull())
    #expect(try CtyValue.set([.unknown(.string), .string("a")]).contains(.string("a")) == .true)
    #expect(
      CtyValue.unknown(.set(.string)).contains(.string("a")) == .unknown(.bool).refinedAsNotNull())
    #expect(CtyValue.unknown(.tuple([.string])).elementCount == 1)
  }
}
