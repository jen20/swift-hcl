import Cty
import Testing

@Suite struct UnknownAsNullTests {
  private static let greeting = CtyType.object(["test": .string])

  // The names are the IDs of the cases, in the `%#v` form of the values.
  static let cases: [(String, CtyValue, CtyValue)] = try! [
    (#"cty.StringVal("hello")"#, .string("hello"), .string("hello")),
    ("cty.NullVal(cty.String)", .null(.string), .null(.string)),
    ("cty.UnknownVal(cty.String)", .unknown(.string), .null(.string)),

    ("cty.NullVal(cty.DynamicPseudoType)", .null(.dynamic), .null(.dynamic)),
    (
      #"cty.NullVal(cty.Object(map[string]cty.Type{"test":cty.String}))"#, .null(greeting),
      .null(greeting)
    ),
    ("cty.DynamicVal", .dynamic, .null(.dynamic)),

    ("cty.ListValEmpty(cty.String)", .emptyList(of: .string), .emptyList(of: .string)),
    (
      #"cty.ListVal([]cty.Value{cty.StringVal("hello")})"#, .list([.string("hello")]),
      .list([.string("hello")])
    ),
    (
      "cty.ListVal([]cty.Value{cty.NullVal(cty.String)})", .list([.null(.string)]),
      .list([.null(.string)])
    ),
    (
      "cty.ListVal([]cty.Value{cty.UnknownVal(cty.String)})", .list([.unknown(.string)]),
      .list([.null(.string)])
    ),

    ("cty.SetValEmpty(cty.String)", .emptySet(of: .string), .emptySet(of: .string)),
    (
      #"cty.SetVal([]cty.Value{cty.StringVal("hello")})"#, .set([.string("hello")]),
      .set([.string("hello")])
    ),
    (
      "cty.SetVal([]cty.Value{cty.NullVal(cty.String)})", .set([.null(.string)]),
      .set([.null(.string)])
    ),
    (
      "cty.SetVal([]cty.Value{cty.UnknownVal(cty.String)})", .set([.unknown(.string)]),
      .set([.null(.string)])
    ),

    ("cty.EmptyTupleVal", .emptyTuple, .emptyTuple),
    (
      #"cty.TupleVal([]cty.Value{cty.StringVal("hello")})"#, .tuple([.string("hello")]),
      .tuple([.string("hello")])
    ),
    (
      "cty.TupleVal([]cty.Value{cty.NullVal(cty.String)})", .tuple([.null(.string)]),
      .tuple([.null(.string)])
    ),
    (
      "cty.TupleVal([]cty.Value{cty.UnknownVal(cty.String)})", .tuple([.unknown(.string)]),
      .tuple([.null(.string)])
    ),

    ("cty.MapValEmpty(cty.String)", .emptyMap(of: .string), .emptyMap(of: .string)),
    (
      #"cty.MapVal(map[string]cty.Value{"greeting":cty.StringVal("hello")})"#,
      .map(["greeting": .string("hello")]), .map(["greeting": .string("hello")])
    ),
    (
      #"cty.MapVal(map[string]cty.Value{"greeting":cty.NullVal(cty.String)})"#,
      .map(["greeting": .null(.string)]), .map(["greeting": .null(.string)])
    ),
    (
      #"cty.MapVal(map[string]cty.Value{"greeting":cty.UnknownVal(cty.String)})"#,
      .map(["greeting": .unknown(.string)]), .map(["greeting": .null(.string)])
    ),

    ("cty.EmptyObjectVal", .emptyObject, .emptyObject),
    (
      #"cty.ObjectVal(map[string]cty.Value{"greeting":cty.StringVal("hello")})"#,
      .object(["greeting": .string("hello")]), .object(["greeting": .string("hello")])
    ),
    (
      #"cty.ObjectVal(map[string]cty.Value{"greeting":cty.NullVal(cty.String)})"#,
      .object(["greeting": .null(.string)]), .object(["greeting": .null(.string)])
    ),
    (
      #"cty.ObjectVal(map[string]cty.Value{"greeting":cty.UnknownVal(cty.String)})"#,
      .object(["greeting": .unknown(.string)]), .object(["greeting": .null(.string)])
    ),

    // Marks should be accepted and preserved verbatim
    (
      #"cty.StringVal("hello").Mark("...")"#, CtyValue.string("hello").marked("..."),
      CtyValue.string("hello").marked("...")
    ),
    (
      #"cty.UnknownVal(cty.String).Mark("...")"#, CtyValue.unknown(.string).marked("..."),
      CtyValue.null(.string).marked("...")
    ),
    (
      #"cty.DynamicVal.Mark("...")"#, CtyValue.dynamic.marked("..."),
      CtyValue.null(.dynamic).marked("...")
    ),
    (
      #"cty.ListVal([]cty.Value{cty.UnknownVal(cty.String)}).Mark("...")"#,
      CtyValue.list([.unknown(.string)]).marked("..."),
      CtyValue.list([.null(.string)]).marked("...")
    ),
    (
      #"cty.ListVal([]cty.Value{cty.UnknownVal(cty.String).Mark("...")})"#,
      .list([CtyValue.unknown(.string).marked("...")]),
      .list([CtyValue.null(.string).marked("...")])
    ),
    (
      #"cty.SetVal([]cty.Value{cty.UnknownVal(cty.String)}).Mark("...")"#,
      CtyValue.set([.unknown(.string)]).marked("..."),
      CtyValue.set([.null(.string)]).marked("...")
    ),
    (
      // This case has the same name as the one before, because a set takes
      // the marks of its elements. #01 at the end tells them apart.
      #"cty.SetVal([]cty.Value{cty.UnknownVal(cty.String)}).Mark("...")#01"#,
      .set([CtyValue.unknown(.string).marked("...")]),
      .set([CtyValue.null(.string).marked("...")])
    ),
    (
      #"cty.TupleVal([]cty.Value{cty.UnknownVal(cty.String)}).Mark("...")"#,
      CtyValue.tuple([.unknown(.string)]).marked("..."),
      CtyValue.tuple([.null(.string)]).marked("...")
    ),
    (
      #"cty.TupleVal([]cty.Value{cty.UnknownVal(cty.String).Mark("...")})"#,
      .tuple([CtyValue.unknown(.string).marked("...")]),
      .tuple([CtyValue.null(.string).marked("...")])
    ),
    (
      #"cty.MapVal(map[string]cty.Value{"greeting":cty.UnknownVal(cty.String)}).Mark("...")"#,
      CtyValue.map(["greeting": .unknown(.string)]).marked("..."),
      CtyValue.map(["greeting": .null(.string)]).marked("...")
    ),
    (
      #"cty.MapVal(map[string]cty.Value{"greeting":cty.UnknownVal(cty.String).Mark("...")})"#,
      .map(["greeting": CtyValue.unknown(.string).marked("...")]),
      .map(["greeting": CtyValue.null(.string).marked("...")])
    ),
    (
      #"cty.ObjectVal(map[string]cty.Value{"greeting":cty.UnknownVal(cty.String)}).Mark("...")"#,
      CtyValue.object(["greeting": .unknown(.string)]).marked("..."),
      CtyValue.object(["greeting": .null(.string)]).marked("...")
    ),
    (
      #"cty.ObjectVal(map[string]cty.Value{"greeting":cty.UnknownVal(cty.String).Mark("...")})"#,
      .object(["greeting": CtyValue.unknown(.string).marked("...")]),
      .object(["greeting": CtyValue.null(.string).marked("...")])
    ),
  ]

  @Test("TestUnknownAsNull", arguments: cases)
  func unknownAsNull(name: String, input: CtyValue, want: CtyValue) {
    #expect(input.replacingUnknownsWithNulls() == want)
  }

  // It works on values nested deeper than a recursive walk can
  // handle.
  @Test func deeplyNestedValue() throws {
    var input = CtyValue.unknown(.string)
    var want = CtyValue.null(.string)
    for i in 0..<100_000 {
      input = try i % 2 == 0 ? .list([input]) : .object(["a": input])
      want = try i % 2 == 0 ? .list([want]) : .object(["a": want])
    }
    #expect(input.replacingUnknownsWithNulls() == want)
  }
}
