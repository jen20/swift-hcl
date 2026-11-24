import Cty
import CtyStdlib
import HCL
import TestSupport
import Testing

struct ParseAndValueCase: Sendable, CustomTestStringConvertible {
  var id: String
  var input: String
  var context: HCLEvaluationContext?
  var want: CtyValue
  var diagnosticCount: Int

  init(
    _ id: String, _ input: String, _ context: HCLEvaluationContext?, _ want: CtyValue,
    _ diagnosticCount: Int
  ) {
    self.id = id
    self.input = input
    self.context = context
    self.want = want
    self.diagnosticCount = diagnosticCount
  }

  var testDescription: String { id }
}

private let parseAndValueCases: [ParseAndValueCase] = try! [
  ParseAndValueCase("1", "1", nil, .number(1), 0),
  ParseAndValueCase("(1)", "(1)", nil, .number(1), 0),
  ParseAndValueCase("(_____1_)", "(\n    1\n)", nil, .number(1), 0),
  ParseAndValueCase("(1", "(1", nil, .number(1), 1),  // Unbalanced parentheses
  ParseAndValueCase("true", "true", nil, .true, 0),
  ParseAndValueCase("false", "false", nil, .false, 0),
  ParseAndValueCase("null", "null", nil, .null(.dynamic), 0),
  ParseAndValueCase("true_true", "true true", nil, .true, 1),  // extra characters after expression
  ParseAndValueCase(
    "foo", "foo", HCLEvaluationContext(variables: ["foo": .string("hello")]), .string("hello"), 0),
  // variables not allowed here
  ParseAndValueCase("bar", "bar", HCLEvaluationContext(), .dynamic, 1),
  ParseAndValueCase(
    "foo.bar", "foo.bar", HCLEvaluationContext(variables: ["foo": .string("hello")]), .dynamic,
    1),  // foo does not have attributes
  ParseAndValueCase(
    "foo.baz", "foo.baz",
    HCLEvaluationContext(variables: ["foo": .object(["baz": .string("hello")])]), .string("hello"),
    0),
  ParseAndValueCase(
    "foo[true]", "foo[true]",  // key is converted to string
    HCLEvaluationContext(variables: ["foo": .object(["true": .string("hello")])]), .string("hello"),
    0),
  ParseAndValueCase(
    "foo[0].baz", "foo[0].baz",
    HCLEvaluationContext(variables: ["foo": .list([.object(["baz": .string("hello")])])]),
    .string("hello"), 0),
]

/// A function whose type function gives an argument error for index 1,
/// which a call never has: a bug in the function that HCL must survive.
private func misbehave(variadic: Bool, message: String = "out of range") -> CtyFunction {
  CtyFunction(
    variadicParameter: variadic ? CtyFunction.Parameter(name: "foo", type: .string) : nil,
    returning: { _ in throw CtyFunction.ArgumentError(index: 1, message: message) },
    implementation: { _, _ in .dynamic })
}

private func unknownNumber(
  notNull: Bool = false, lower: (Int, Bool)? = nil, upper: (Int, Bool)? = nil
) -> CtyValue {
  func bound(_ bound: (value: Int, isInclusive: Bool)?) -> CtyValueRange.Bound {
    guard let bound else { return .unbounded }
    return bound.isInclusive ? .inclusive(.number(bound.value)) : .exclusive(.number(bound.value))
  }
  return CtyValue.unknown(.number).refined {
    if notNull { $0.excludeNull() }
    $0.limitNumber(from: bound(lower), to: bound(upper))
  }
}

private func unknownSetOfString(notNull: Bool = false, _ lower: Int, _ upper: Int) -> CtyValue {
  CtyValue.unknown(.set(.string)).refined {
    if notNull { $0.excludeNull() }
    $0.limitLength(to: lower...upper)
  }
}

private let operatorCases: [ParseAndValueCase] = try! [
  ParseAndValueCase("(2+3)", "(2+3)", nil, .number(5), 0),
  ParseAndValueCase("2*5+1", "2*5+1", nil, .number(11), 0),
  ParseAndValueCase("9%8", "9%8", nil, .number(1), 0),
  ParseAndValueCase(
    "(2+unk)", "(2+unk)", HCLEvaluationContext(variables: ["unk": .unknown(.number)]),
    CtyValue.unknown(.number).refinedAsNotNull(), 0),
  ParseAndValueCase(
    "(2+unk)#01", "(2+unk)", HCLEvaluationContext(variables: ["unk": .dynamic]),
    CtyValue.unknown(.number).refinedAsNotNull(), 0),
  ParseAndValueCase(
    "(unk+unk)", "(unk+unk)", HCLEvaluationContext(variables: ["unk": .dynamic]),
    CtyValue.unknown(.number).refinedAsNotNull(), 0),
  ParseAndValueCase("(2+true)", "(2+true)", nil, .unknown(.number), 1),  // unsuitable right operand
  ParseAndValueCase("(false+true)", "(false+true)", nil, .unknown(.number), 2),  // each operand
  ParseAndValueCase("(5_==_5)", "(5 == 5)", nil, .true, 0),
  ParseAndValueCase("(5_==_4)", "(5 == 4)", nil, .false, 0),
  ParseAndValueCase("(1_==_true)", "(1 == true)", nil, .false, 0),
  ParseAndValueCase("(-_2)", "(- 2)", nil, .number(-2), 0),
  ParseAndValueCase("(!_true)", "(! true)", nil, .false, 0),
  ParseAndValueCase(
    "concat(var.unknownlist...)", "concat(var.unknownlist...)",
    HCLEvaluationContext(
      variables: ["var": .object(["unknownlist": .unknown(.dynamic)])],
      functions: ["concat": CtyFunction.concat]),
    .dynamic, 0),
  ParseAndValueCase(
    "misbehave()", "misbehave()",
    HCLEvaluationContext(functions: ["misbehave": misbehave(variadic: false)]),
    .dynamic, 1),  // Call to function "misbehave" failed: out of range
  ParseAndValueCase(
    "misbehave()_/*_variadic_*/", "misbehave() /* variadic */",
    HCLEvaluationContext(functions: ["misbehave": misbehave(variadic: true)]),
    .dynamic, 1),  // Invalid value for "foo" parameter: out of range
  ParseAndValueCase(
    "nullstr_==_nullstr", "nullstr == nullstr",
    HCLEvaluationContext(variables: ["nullstr": .null(.string)]), .true, 0),
  ParseAndValueCase(
    "nullstr_==_null", "nullstr == null",
    HCLEvaluationContext(variables: ["nullstr": .null(.string)]), .true, 0),
  ParseAndValueCase(
    "nullstr_==_nullnum", "nullstr == nullnum",
    HCLEvaluationContext(variables: ["nullstr": .null(.string), "nullnum": .null(.number)]), .true,
    0),
  ParseAndValueCase(
    // The left side keeps the right side from its evaluation.
    "nullobj_!=_null_&&_nullobj.is_thingy", "nullobj != null && nullobj.is_thingy",
    HCLEvaluationContext(variables: ["nullobj": .null(.object(["is_thingy": .bool]))]), .false, 0),
  ParseAndValueCase(
    "nullobj_==_null_||_nullobj.is_thingy", "nullobj == null || nullobj.is_thingy",
    HCLEvaluationContext(variables: ["nullobj": .null(.object(["is_thingy": .bool]))]), .true, 0),
  // A short circuit keeps the marks.
  ParseAndValueCase(
    "lhsTrue_||_rhsUnknown", "lhsTrue || rhsUnknown",
    HCLEvaluationContext(variables: [
      "lhsTrue": CtyValue.true.marked("a"), "rhsUnknown": CtyValue.unknown(.bool).marked("b"),
    ]),
    CtyValue.true.marked("a").marked("b"), 0),
  ParseAndValueCase(
    "lhsUnknown_||_rhsTrue", "lhsUnknown || rhsTrue",
    HCLEvaluationContext(variables: [
      "rhsTrue": CtyValue.true.marked("a"), "lhsUnknown": CtyValue.unknown(.bool).marked("b"),
    ]),
    CtyValue.true.marked("a").marked("b"), 0),
  ParseAndValueCase(
    "lhsUnknown_&&_rhsFalse", "lhsUnknown && rhsFalse",
    HCLEvaluationContext(variables: [
      "rhsFalse": CtyValue.false.marked("a"), "lhsUnknown": CtyValue.unknown(.bool).marked("b"),
    ]),
    CtyValue.false.marked("a").marked("b"), 0),
  ParseAndValueCase(
    "lhsFalse_&&_rhsUnknown", "lhsFalse && rhsUnknown",
    HCLEvaluationContext(variables: [
      "lhsFalse": CtyValue.false.marked("a"), "rhsUnknown": CtyValue.unknown(.bool).marked("b"),
    ]),
    CtyValue.false.marked("a").marked("b"), 0),
  ParseAndValueCase(
    "true_?_var_:_null", "true ? var : null",
    HCLEvaluationContext(variables: ["var": .object(["a": .string("A")])]),
    .object(["a": .string("A")]), 0),
  ParseAndValueCase(
    "true_?_var_:_null#01", "true ? var : null",
    HCLEvaluationContext(variables: ["var": .unknown(.dynamic)]),
    .unknown(.dynamic), 0),
  ParseAndValueCase("false_?_null:_null", "false ? null: null", nil, .null(.dynamic), 0),
  ParseAndValueCase(
    "unknown_?_1_:_0", "unknown ? 1 : 0",
    HCLEvaluationContext(variables: ["unknown": .unknown(.bool)]),
    unknownNumber(notNull: true, lower: (0, true), upper: (1, true)), 0),
  ParseAndValueCase(
    "unknown_?_0_:_1", "unknown ? 0 : 1",
    HCLEvaluationContext(variables: ["unknown": .unknown(.bool)]),
    unknownNumber(notNull: true, lower: (0, true), upper: (1, true)), 0),
  ParseAndValueCase(
    "unknown_?_i_:_j", "unknown ? i : j",
    HCLEvaluationContext(variables: [
      "unknown": .unknown(.bool), "i": .null(.number), "j": .null(.number),
    ]),
    .null(.number), 0),
  ParseAndValueCase(
    "unknown_?_im_:_jm", "unknown ? im : jm",
    HCLEvaluationContext(variables: [
      "unknown": .unknown(.bool), "im": CtyValue.null(.number).marked("a"),
      "jm": CtyValue.null(.number).marked("b"),
    ]),
    CtyValue.null(.number).marked("a").marked("b"), 0),
  ParseAndValueCase(
    "unknown_?_im_:_jm#01", "unknown ? im : jm",
    HCLEvaluationContext(variables: [
      "unknown": CtyValue.unknown(.bool).marked("a"), "im": .unknown(.number),
      "jm": CtyValue.unknown(.number).marked("b"),
    ]),
    // The empty refinement does nothing here.
    unknownNumber().marked("a").marked("b"), 0),
  ParseAndValueCase(
    "unknown_?_ix_:_jx", "unknown ? ix : jx",
    HCLEvaluationContext(variables: [
      "unknown": .unknown(.bool), "ix": .unknown(.number), "jx": .unknown(.number),
    ]),
    unknownNumber(), 0),
  ParseAndValueCase(
    "unknown_?_ir_:_jr", "unknown ? ir : jr",
    HCLEvaluationContext(variables: [
      "unknown": .unknown(.bool),
      "ir": unknownNumber(lower: (1, false), upper: (3, false)),
      "jr": unknownNumber(lower: (2, true), upper: (4, true)),
    ]),
    unknownNumber(lower: (1, false), upper: (4, true)), 0),
  ParseAndValueCase(
    "unknown_?_a_:_b", "unknown ? a : b",
    HCLEvaluationContext(variables: [
      "unknown": .unknown(.bool), "a": CtyValue.unknown(.bool).refinedAsNotNull(),
      "b": CtyValue.unknown(.bool).refinedAsNotNull(),
    ]),
    CtyValue.unknown(.bool).refinedAsNotNull(), 0),
  ParseAndValueCase(
    "unknown_?_al_:_bl", "unknown ? al : bl",
    HCLEvaluationContext(variables: [
      "unknown": .unknown(.bool), "al": .emptyList(of: .string), "bl": .emptyList(of: .string),
    ]),
    .emptyList(of: .string), 0),  // deduced through refinements
  ParseAndValueCase(
    "unknown_?_am_:_bm", "unknown ? am : bm",
    HCLEvaluationContext(variables: [
      "unknown": .unknown(.bool), "am": .emptyMap(of: .string),
      "bm": CtyValue.emptyMap(of: .string).marked("test"),
    ]),
    CtyValue.emptyMap(of: .string).marked("test"), 0),  // deduced through refinements
  ParseAndValueCase(
    "unknown_?_ar_:_br", "unknown ? ar : br",
    HCLEvaluationContext(variables: [
      "unknown": .unknown(.bool), "ar": unknownSetOfString(1, 3), "br": unknownSetOfString(2, 4),
    ]),
    unknownSetOfString(1, 4), 0),
  ParseAndValueCase(
    "unknown_?_arn_:_brn", "unknown ? arn : brn",
    HCLEvaluationContext(variables: [
      "unknown": .unknown(.bool), "arn": unknownSetOfString(notNull: true, 1, 2),
      "brn": unknownSetOfString(notNull: true, 3, 4),
    ]),
    unknownSetOfString(notNull: true, 1, 4), 0),
  ParseAndValueCase(
    "unknown_?_amr_:_bmr", "unknown ? amr : bmr",
    HCLEvaluationContext(variables: [
      "unknown": .unknown(.bool),
      "amr": CtyValue.unknown(.set(.string)).marked("test").refined {
        $0.limitLength(to: 1...)
        $0.limitLength(to: ...2)
      },
      "bmr": CtyValue.unknown(.set(.string)).marked("test").refined {
        $0.limitLength(to: 3...)
        $0.limitLength(to: ...4)
      },
    ]),
    unknownSetOfString(1, 4).marked("test"), 0),
  ParseAndValueCase(
    "unknown_?_a_:_b#01", "unknown ? a : b",
    HCLEvaluationContext(variables: [
      "unknown": .unknown(.bool), "a": .emptyList(of: .string), "b": .list([.unknown(.string)]),
    ]),
    CtyValue.unknown(.list(.string)).refined {
      $0.excludeNull()
      $0.limitLength(to: ...1)
    },
    0),
  ParseAndValueCase(
    "unknown_?_a_:_b#02", "unknown ? a : b",
    HCLEvaluationContext(variables: [
      "unknown": .unknown(.bool), "a": .list([.string("hello")]), "b": .list([.unknown(.string)]),
    ]),
    .list([.unknown(.string)]), 0),  // deduced through refinements
  ParseAndValueCase(
    // A marked condition.
    "var.foo_?_1_:_0", "var.foo ? 1 : 0",
    HCLEvaluationContext(variables: ["var": CtyValue.object(["foo": .true]).marked("sensitive")]),
    CtyValue.number(1).marked("sensitive"), 0),
  ParseAndValueCase(
    // Collection types convert automatically.
    "true_?_listOf1Tuple_:_listOf0Tuple", "true ? listOf1Tuple : listOf0Tuple",
    HCLEvaluationContext(variables: [
      "listOf1Tuple": .list([.tuple([.true])]), "listOf0Tuple": .list([.emptyTuple]),
    ]),
    .list([.list([.true])]), 0),
  ParseAndValueCase(
    "true_?_setOf1Tuple_:_setOf0Tuple", "true ? setOf1Tuple : setOf0Tuple",
    HCLEvaluationContext(variables: [
      "setOf1Tuple": .set([.tuple([.true])]), "setOf0Tuple": .set([.emptyTuple]),
    ]),
    .set([.list([.true])]), 0),
  ParseAndValueCase(
    // The expansion of a marked argument.
    "min(xs...)", "min(xs...)",
    HCLEvaluationContext(
      variables: ["xs": CtyValue.list([.number(3), .number(1), .number(4)]).marked("sensitive")],
      functions: ["min": CtyFunction.min]),
    CtyValue.number(1).marked("sensitive"), 0),
  // foo does not exist. The diagnostics of a short circuit stay.
  ParseAndValueCase(
    "foo(value)_&&_true", "foo(value) && true", HCLEvaluationContext(),
    CtyValue.unknown(.bool).refinedAsNotNull(), 1),
  // foo does not exist, but the short circuit wins.
  ParseAndValueCase(
    "foo(value)_&&_false", "foo(value) && false", HCLEvaluationContext(), .false, 0),
  ParseAndValueCase(
    "foo(value)_||_false", "foo(value) || false", HCLEvaluationContext(),
    CtyValue.unknown(.bool).refinedAsNotNull(), 1),
  ParseAndValueCase("foo(value)_||_true", "foo(value) || true", HCLEvaluationContext(), .true, 0),
]

private func objectOfName(_ type: CtyType) -> CtyType { .object(["name": type]) }

private let collectionCases: [ParseAndValueCase] = try! [
  // The argument cannot be null.
  ParseAndValueCase(
    "concat([1,_null]...)", "concat([1, null]...)",
    HCLEvaluationContext(functions: ["concat": CtyFunction.concat]), .dynamic, 1),
  ParseAndValueCase(
    "misbehave([]...)", "misbehave([]...)",
    HCLEvaluationContext(functions: ["misbehave": misbehave(variadic: true)]),
    .dynamic, 1),  // Invalid value for "foo" parameter: out of range
  ParseAndValueCase("[]", "[]", nil, .emptyTuple, 0),
  ParseAndValueCase("[1]", "[1]", nil, .tuple([.number(1)]), 0),
  ParseAndValueCase("[1,]", "[1,]", nil, .tuple([.number(1)]), 0),
  ParseAndValueCase("[1,true]", "[1,true]", nil, .tuple([.number(1), .true]), 0),
  ParseAndValueCase("[___1,___true_]", "[\n  1,\n  true\n]", nil, .tuple([.number(1), .true]), 0),
  ParseAndValueCase("{}", "{}", nil, .emptyObject, 0),
  // A null value cannot be the collection.
  ParseAndValueCase("[for_v_in_null:_v]", "[for v in null: v]", nil, .dynamic, 1),
  ParseAndValueCase(
    "[for_v_in_unk:_v]", "[for v in unk: v]",
    HCLEvaluationContext(variables: ["unk": .unknown(.list(.string))]), .dynamic, 0),
  ParseAndValueCase(
    "[for_v_in_unk:_v]#01", "[for v in unk: v]",
    HCLEvaluationContext(variables: ["unk": .dynamic]), .dynamic, 0),
  // A string cannot be the collection, even if it is unknown.
  ParseAndValueCase(
    "[for_v_in_unk:_v]#02", "[for v in unk: v]",
    HCLEvaluationContext(variables: ["unk": .unknown(.string)]), .dynamic, 1),
  ParseAndValueCase(
    // A marked map gives a marked object.
    "{for_k,_v_in_things:_k_=>_!v}", "{for k, v in things: k => !v}",
    HCLEvaluationContext(variables: [
      "things": CtyValue.map(["a": .true, "b": .false]).marked("sensitive")
    ]),
    CtyValue.object(["a": .false, "b": .true]).marked("sensitive"), 0),
  ParseAndValueCase(
    // A marked element of a map keeps its marks.
    "{for_k,_v_in_things:_k_=>_!v}#01", "{for k, v in things: k => !v}",
    HCLEvaluationContext(variables: [
      "things": .map(["a": CtyValue.true.marked("sensitive"), "b": .false])
    ]),
    .object(["a": CtyValue.false.marked("sensitive"), "b": .true]), 0),
  ParseAndValueCase(
    // A for expression over a sequence with a marked condition.
    "[for_x_in_things:_x_if_x_!=_secret]", "[for x in things: x if x != secret]",
    HCLEvaluationContext(variables: [
      "things": .list([.string("a"), .string("b"), .string("c")]),
      "secret": CtyValue.string("b").marked("sensitive"),
    ]),
    CtyValue.tuple([.string("a"), .string("c")]).marked("sensitive"), 0),
  ParseAndValueCase(
    // A for expression over a map with a marked condition.
    "{_for_k,_v_in_things:_k_=>_v_if_k_!=_secret_}",
    "{ for k, v in things: k => v if k != secret }",
    HCLEvaluationContext(variables: [
      "things": .map(["a": .true, "b": .false, "c": .false]),
      "secret": CtyValue.string("b").marked("sensitive"),
    ]),
    CtyValue.object(["a": .true, "c": .false]).marked("sensitive"), 0),
  ParseAndValueCase(
    "{_for_k,_v_in_things:_k_=>_v_if_k_!=_unknown_secret_}",
    "{ for k, v in things: k => v if k != unknown_secret }",
    HCLEvaluationContext(variables: [
      "things": .map(["a": .true, "b": .false, "c": .false]),
      "unknown_secret": CtyValue.unknown(.string).marked("sensitive"),
    ]),
    CtyValue.dynamic.marked("sensitive"), 0),
  ParseAndValueCase(
    "[_for_v_in_things:_v_if_v_!=_unknown_secret_]",
    "[ for v in things: v if v != unknown_secret ]",
    HCLEvaluationContext(variables: [
      "things": .tuple([.string("a"), .string("b")]),
      "unknown_secret": CtyValue.unknown(.string).marked("sensitive"),
    ]),
    CtyValue.dynamic.marked("sensitive"), 0),
  ParseAndValueCase(
    "[_for_v_in_things:_v_if_v_!=_secret_]", "[ for v in things: v if v != secret ]",
    HCLEvaluationContext(variables: [
      "things": .tuple([CtyValue.unknown(.string).marked("mark"), .string("b")]),
      "secret": CtyValue.string("b").marked("sensitive"),
    ]),
    CtyValue.dynamic.marked("mark").marked("sensitive"), 0),
  ParseAndValueCase("null[*]", "null[*]", nil, .emptyTuple, 0),
  ParseAndValueCase(
    "set.*.name", "set.*.name",
    HCLEvaluationContext(variables: ["set": .set([.object(["name": .string("Steve")])])]),
    .list([.string("Steve")]), 0),
  ParseAndValueCase(
    "unkstr[*]", "unkstr[*]", HCLEvaluationContext(variables: ["unkstr": .unknown(.string)]),
    .dynamic, 0),
  ParseAndValueCase(
    // A definitely not null unknown string gives a tuple of one element.
    "unkstr[*]#01", "unkstr[*]",
    HCLEvaluationContext(variables: ["unkstr": CtyValue.unknown(.string).refinedAsNotNull()]),
    .tuple([CtyValue.unknown(.string).refinedAsNotNull()]), 0),
  ParseAndValueCase(
    "unkstr.*.name", "unkstr.*.name",
    HCLEvaluationContext(variables: ["unkstr": .unknown(.string)]),
    .dynamic, 1),  // a string has no attribute "name"
  ParseAndValueCase(
    "dyn.*.name", "dyn.*.name", HCLEvaluationContext(variables: ["dyn": .dynamic]), .dynamic, 0),
  ParseAndValueCase(
    "unkobj.*.name", "unkobj.*.name",
    HCLEvaluationContext(variables: ["unkobj": .unknown(objectOfName(.string))]), .dynamic, 0),
  ParseAndValueCase(
    "unkobj.*.name#01", "unkobj.*.name",
    HCLEvaluationContext(variables: [
      "unkobj": CtyValue.unknown(objectOfName(.string)).refinedAsNotNull()
    ]),
    .tuple([.unknown(.string)]), 0),
  ParseAndValueCase(
    "unkobj.*.names", "unkobj.*.names",
    HCLEvaluationContext(variables: ["unkobj": .unknown(.object(["names": .list(.string)]))]),
    .dynamic, 0),
  ParseAndValueCase(
    "unklistobj.*.name", "unklistobj.*.name",
    HCLEvaluationContext(variables: ["unklistobj": .unknown(.list(objectOfName(.string)))]),
    CtyValue.unknown(.list(.string)).refinedAsNotNull(), 0),
  ParseAndValueCase(
    "unklistobj.*.name#01", "unklistobj.*.name",
    HCLEvaluationContext(variables: [
      "unklistobj": CtyValue.unknown(.list(objectOfName(.string))).refined {
        $0.limitLength(to: ...5)
      }
    ]),
    CtyValue.unknown(.list(.string)).refined {
      $0.excludeNull()
      $0.limitLength(to: ...5)
    },
    0),
  ParseAndValueCase(
    "unktupleobj.*.name", "unktupleobj.*.name",
    HCLEvaluationContext(variables: [
      "unktupleobj": .unknown(.tuple([objectOfName(.string), objectOfName(.bool)]))
    ]),
    CtyValue.unknown(.tuple([.string, .bool])).refinedAsNotNull(), 0),
  ParseAndValueCase(
    "nullobj.*.name", "nullobj.*.name",
    HCLEvaluationContext(variables: ["nullobj": .null(objectOfName(.string))]), .emptyTuple, 0),
  ParseAndValueCase(
    "nulllist.*.name", "nulllist.*.name",
    HCLEvaluationContext(variables: ["nulllist": .null(.list(objectOfName(.string)))]),
    .dynamic, 1),  // splat cannot be applied to null sequence
  ParseAndValueCase(
    "listofobj[*].scalar[*]", "listofobj[*].scalar[*]",
    HCLEvaluationContext(variables: [
      "listofobj": .list([
        .object(["scalar": .string("foo")]), .object(["scalar": .string("bar")]),
      ])
    ]),
    // The second splat makes each scalar a tuple of one element.
    .list([.tuple([.string("foo")]), .tuple([.string("bar")])]), 0),
  ParseAndValueCase(
    // Two splat rules interact badly here: the outer splat of a list wants
    // to give a list, and the inner splat of a scalar gives tuple types that
    // depend on whether the scalar is null. A list cannot have elements of
    // different types, so this is an error.
    "listofobj[*].scalar[*]#01", "listofobj[*].scalar[*]",
    HCLEvaluationContext(variables: [
      "listofobj": .list([
        .object(["scalar": .null(.string)]), .object(["scalar": .string("bar")]),
      ])
    ]),
    .dynamic, 1),  // nested splat gives elements of different types
  ParseAndValueCase(
    // A splat of a sensitive collection.
    "maps.*.enabled", "maps.*.enabled",
    HCLEvaluationContext(variables: [
      "maps": CtyValue.list([.map(["enabled": .true]), .map(["enabled": .false])])
        .marked("sensitive")
    ]),
    CtyValue.list([.true, .false]).marked("sensitive"), 0),
  ParseAndValueCase(
    // A splat of a sensitive unknown collection.
    "maps.*.enabled#01", "maps.*.enabled",
    HCLEvaluationContext(variables: [
      "maps": CtyValue.unknown(.list(.map(.bool))).marked("sensitive")
    ]),
    CtyValue.unknown(.list(.bool)).refinedAsNotNull().marked("sensitive"), 0),
  ParseAndValueCase(
    // A splat of a sensitive unknown value that is not a collection.
    "not_a_list.*", "not_a_list.*",
    HCLEvaluationContext(variables: [
      "not_a_list": CtyValue.unknown(.emptyObject).refinedAsNotNull().marked("sensitive")
    ]),
    CtyValue.tuple([CtyValue.unknown(.emptyObject).refinedAsNotNull().marked("sensitive")])
      .marked("sensitive"), 0),
  ParseAndValueCase(
    // A splat of a sensitive unknown collection that is not null.
    "maps.*.enabled#02", "maps.*.enabled",
    HCLEvaluationContext(variables: [
      "maps": CtyValue.unknown(.list(.map(.bool))).refinedAsNotNull().marked("sensitive")
    ]),
    CtyValue.unknown(.list(.bool)).refinedAsNotNull().marked("sensitive"), 0),
  ParseAndValueCase(
    // A splat of a collection with sensitive elements.
    "maps.*.x", "maps.*.x",
    HCLEvaluationContext(variables: [
      "maps": .list([
        .map(["x": CtyValue.string("foo").marked("sensitive")]), .map(["x": .string("bar")]),
      ])
    ]),
    .list([CtyValue.string("foo").marked("sensitive"), .string("bar")]), 0),
  ParseAndValueCase("[][0]", "[][0]", nil, .dynamic, 1),  // invalid index
  ParseAndValueCase(
    "[][negate(0)]", "[][negate(0)]",
    HCLEvaluationContext(functions: ["negate": CtyFunction.negate]),
    .dynamic, 1),  // invalid index
  ParseAndValueCase(
    // With an unknown bool on the left, && may short-circuit, so the
    // result waits until the value is known.
    "unknown_<_4_&&_list[zero]", "unknown < 4 && list[zero]",
    HCLEvaluationContext(variables: [
      "unknown": .unknown(.number), "zero": .number(0), "list": .emptyList(of: .bool),
    ]),
    CtyValue.unknown(.bool).refinedAsNotNull(), 0),
  ParseAndValueCase(
    "unknown_>_4_||_list[zero]", "unknown > 4 || list[zero]",
    HCLEvaluationContext(variables: [
      "unknown": .unknown(.number), "zero": .number(0), "list": .emptyList(of: .bool),
    ]),
    CtyValue.unknown(.bool).refinedAsNotNull(), 0),
]

private let traversalsAndSplatsCases: [ParseCase<any HCLSyntax.Expression>] = [
  ParseCase(
    "TestParseExpression_traversalsAndSplats/foo", "foo", 0,
    HCLSyntax.ScopeTraversalExpression(
      traversal: HCLTraversal("foo", range: rg(0, 1, 1, 3, 1, 4)),
      range: rg(0, 1, 1, 3, 1, 4))
  ),
  ParseCase(
    "TestParseExpression_traversalsAndSplats/foo.bar", "foo.bar", 0,
    HCLSyntax.ScopeTraversalExpression(
      traversal: HCLTraversal(
        "foo", range: rg(0, 1, 1, 3, 1, 4), path: [.attribute("bar", range: rg(3, 1, 4, 7, 1, 8))]),
      range: rg(0, 1, 1, 7, 1, 8))
  ),
  ParseCase(
    "TestParseExpression_traversalsAndSplats/foo[0]", "foo[0]", 0,
    HCLSyntax.ScopeTraversalExpression(
      traversal: HCLTraversal(
        "foo", range: rg(0, 1, 1, 3, 1, 4), path: [.index(.number(0), range: rg(3, 1, 4, 6, 1, 7))]),
      range: rg(0, 1, 1, 6, 1, 7))
  ),
  ParseCase(
    "TestParseExpression_traversalsAndSplats/foo[\"bar\"]", "foo[\"bar\"]", 0,
    HCLSyntax.ScopeTraversalExpression(
      traversal: HCLTraversal(
        "foo", range: rg(0, 1, 1, 3, 1, 4),
        path: [.index(.string("bar"), range: rg(3, 1, 4, 10, 1, 11))]),
      range: rg(0, 1, 1, 10, 1, 11))
  ),
  ParseCase(
    "TestParseExpression_traversalsAndSplats/foo[true]", "foo[true]", 0,
    HCLSyntax.ScopeTraversalExpression(
      traversal: HCLTraversal(
        "foo", range: rg(0, 1, 1, 3, 1, 4), path: [.index(.true, range: rg(3, 1, 4, 9, 1, 10))]),
      range: rg(0, 1, 1, 9, 1, 10))
  ),
  ParseCase(
    "TestParseExpression_traversalsAndSplats/foo[0].bar", "foo[0].bar", 0,
    HCLSyntax.ScopeTraversalExpression(
      traversal: HCLTraversal(
        "foo", range: rg(0, 1, 1, 3, 1, 4),
        path: [
          .index(.number(0), range: rg(3, 1, 4, 6, 1, 7)),
          .attribute("bar", range: rg(6, 1, 7, 10, 1, 11)),
        ]),
      range: rg(0, 1, 1, 10, 1, 11))
  ),
  ParseCase(
    "TestParseExpression_traversalsAndSplats/foo[*]", "foo[*]", 0,
    HCLSyntax.SplatExpression(
      source: HCLSyntax.ScopeTraversalExpression(
        traversal: HCLTraversal("foo", range: rg(0, 1, 1, 3, 1, 4)),
        range: rg(0, 1, 1, 3, 1, 4)),
      each: HCLSyntax.AnonymousSymbolExpression(range: rg(3, 1, 4, 6, 1, 7)),
      item: HCLSyntax.AnonymousSymbolExpression(range: rg(3, 1, 4, 6, 1, 7)),
      range: rg(0, 1, 1, 6, 1, 7),
      markerRange: rg(3, 1, 4, 6, 1, 7))
  ),
  ParseCase(
    "TestParseExpression_traversalsAndSplats/foo[*].bar", "foo[*].bar", 0,
    HCLSyntax.SplatExpression(
      source: HCLSyntax.ScopeTraversalExpression(
        traversal: HCLTraversal("foo", range: rg(0, 1, 1, 3, 1, 4)),
        range: rg(0, 1, 1, 3, 1, 4)),
      each: HCLSyntax.RelativeTraversalExpression(
        source: HCLSyntax.AnonymousSymbolExpression(range: rg(3, 1, 4, 6, 1, 7)),
        traversal: [
          .attribute("bar", range: rg(6, 1, 7, 10, 1, 11))
        ],
        range: rg(3, 1, 4, 10, 1, 11)),
      item: HCLSyntax.AnonymousSymbolExpression(range: rg(3, 1, 4, 6, 1, 7)),
      range: rg(0, 1, 1, 10, 1, 11),
      markerRange: rg(3, 1, 4, 6, 1, 7))
  ),
  ParseCase(
    "TestParseExpression_traversalsAndSplats/foo[*][0]", "foo[*][0]", 0,
    HCLSyntax.SplatExpression(
      source: HCLSyntax.ScopeTraversalExpression(
        traversal: HCLTraversal("foo", range: rg(0, 1, 1, 3, 1, 4)),
        range: rg(0, 1, 1, 3, 1, 4)),
      each: HCLSyntax.RelativeTraversalExpression(
        source: HCLSyntax.AnonymousSymbolExpression(range: rg(3, 1, 4, 6, 1, 7)),
        traversal: [
          .index(.number(0), range: rg(6, 1, 7, 9, 1, 10))
        ],
        range: rg(3, 1, 4, 9, 1, 10)),
      item: HCLSyntax.AnonymousSymbolExpression(range: rg(3, 1, 4, 6, 1, 7)),
      range: rg(0, 1, 1, 9, 1, 10),
      markerRange: rg(3, 1, 4, 6, 1, 7))
  ),
  ParseCase(
    "TestParseExpression_traversalsAndSplats/foo[*].bar[*]", "foo[*].bar[*]", 0,
    HCLSyntax.SplatExpression(
      source: HCLSyntax.ScopeTraversalExpression(
        traversal: HCLTraversal("foo", range: rg(0, 1, 1, 3, 1, 4)),
        range: rg(0, 1, 1, 3, 1, 4)),
      each: HCLSyntax.SplatExpression(
        source: HCLSyntax.RelativeTraversalExpression(
          source: HCLSyntax.AnonymousSymbolExpression(range: rg(3, 1, 4, 6, 1, 7)),
          traversal: [
            .attribute("bar", range: rg(6, 1, 7, 10, 1, 11))
          ],
          range: rg(3, 1, 4, 10, 1, 11)),
        each: HCLSyntax.AnonymousSymbolExpression(range: rg(10, 1, 11, 13, 1, 14)),
        item: HCLSyntax.AnonymousSymbolExpression(range: rg(10, 1, 11, 13, 1, 14)),
        range: rg(3, 1, 4, 13, 1, 14),
        markerRange: rg(10, 1, 11, 13, 1, 14)),
      item: HCLSyntax.AnonymousSymbolExpression(range: rg(3, 1, 4, 6, 1, 7)),
      range: rg(0, 1, 1, 13, 1, 14),
      markerRange: rg(3, 1, 4, 6, 1, 7))
  ),
  ParseCase(
    "TestParseExpression_traversalsAndSplats/foo[*].bar[*].baz", "foo[*].bar[*].baz", 0,
    HCLSyntax.SplatExpression(
      source: HCLSyntax.ScopeTraversalExpression(
        traversal: HCLTraversal("foo", range: rg(0, 1, 1, 3, 1, 4)),
        range: rg(0, 1, 1, 3, 1, 4)),
      each: HCLSyntax.SplatExpression(
        source: HCLSyntax.RelativeTraversalExpression(
          source: HCLSyntax.AnonymousSymbolExpression(range: rg(3, 1, 4, 6, 1, 7)),
          traversal: [
            .attribute("bar", range: rg(6, 1, 7, 10, 1, 11))
          ],
          range: rg(3, 1, 4, 10, 1, 11)),
        each: HCLSyntax.RelativeTraversalExpression(
          source: HCLSyntax.AnonymousSymbolExpression(range: rg(10, 1, 11, 13, 1, 14)),
          traversal: [
            .attribute("baz", range: rg(13, 1, 14, 17, 1, 18))
          ],
          range: rg(10, 1, 11, 17, 1, 18)),
        item: HCLSyntax.AnonymousSymbolExpression(range: rg(10, 1, 11, 13, 1, 14)),
        range: rg(3, 1, 4, 17, 1, 18),
        markerRange: rg(10, 1, 11, 13, 1, 14)),
      item: HCLSyntax.AnonymousSymbolExpression(range: rg(3, 1, 4, 6, 1, 7)),
      range: rg(0, 1, 1, 17, 1, 18),
      markerRange: rg(3, 1, 4, 6, 1, 7))
  ),
  ParseCase(
    "TestParseExpression_traversalsAndSplats/foo[*][*].bar", "foo[*][*].bar", 0,
    HCLSyntax.SplatExpression(
      source: HCLSyntax.ScopeTraversalExpression(
        traversal: HCLTraversal("foo", range: rg(0, 1, 1, 3, 1, 4)),
        range: rg(0, 1, 1, 3, 1, 4)),
      each: HCLSyntax.SplatExpression(
        source: HCLSyntax.AnonymousSymbolExpression(range: rg(3, 1, 4, 6, 1, 7)),
        each: HCLSyntax.RelativeTraversalExpression(
          source: HCLSyntax.AnonymousSymbolExpression(range: rg(6, 1, 7, 9, 1, 10)),
          traversal: [
            .attribute("bar", range: rg(9, 1, 10, 13, 1, 14))
          ],
          range: rg(6, 1, 7, 13, 1, 14)),
        item: HCLSyntax.AnonymousSymbolExpression(range: rg(6, 1, 7, 9, 1, 10)),
        range: rg(3, 1, 4, 13, 1, 14),
        markerRange: rg(6, 1, 7, 9, 1, 10)),
      item: HCLSyntax.AnonymousSymbolExpression(range: rg(3, 1, 4, 6, 1, 7)),
      range: rg(0, 1, 1, 13, 1, 14),
      markerRange: rg(3, 1, 4, 6, 1, 7))
  ),
]

// The cases with a template or a heredoc in their input.
private let templateCases: [ParseAndValueCase] = try! [
  ParseAndValueCase("(\"true\"_==_true)", "(\"true\" == true)", nil, CtyValue.false, 0),
  ParseAndValueCase("(true_==_\"true\")", "(true == \"true\")", nil, CtyValue.false, 0),
  ParseAndValueCase("(true_!=_\"true\")", "(true != \"true\")", nil, CtyValue.true, 0),
  ParseAndValueCase("\"hello\"", "\"hello\"", nil, CtyValue.string("hello"), 0),
  ParseAndValueCase(
    "\"hello\\nworld\"", "\"hello\\nworld\"", nil, CtyValue.string("hello\nworld"), 0),
  ParseAndValueCase("\"unclosed", "\"unclosed", nil, CtyValue.string("unclosed"), 1),
  ParseAndValueCase(
    "\"hello_${\"world\"}\"", "\"hello ${\"world\"}\"", nil, CtyValue.string("hello world"), 0),
  ParseAndValueCase(
    "\"hello_${12.5}\"", "\"hello ${12.5}\"", nil, CtyValue.string("hello 12.5"), 0),
  ParseAndValueCase(
    "\"silly_${\"${\"nesting\"}\"}\"", "\"silly ${\"${\"nesting\"}\"}\"", nil,
    CtyValue.string("silly nesting"), 0),
  ParseAndValueCase(
    "\"silly_${\"${true}\"}\"", "\"silly ${\"${true}\"}\"", nil, CtyValue.string("silly true"), 0),
  ParseAndValueCase(
    "\"hello_$${escaped}\"", "\"hello $${escaped}\"", nil, CtyValue.string("hello ${escaped}"), 0),
  ParseAndValueCase(
    "\"hello_$$nonescape\"", "\"hello $$nonescape\"", nil, CtyValue.string("hello $$nonescape"), 0),
  ParseAndValueCase("\"$\"", "\"$\"", nil, CtyValue.string("$"), 0),
  ParseAndValueCase("\"%\"", "\"%\"", nil, CtyValue.string("%"), 0),
  ParseAndValueCase(
    "upper(\"foo\")", "upper(\"foo\")",
    HCLEvaluationContext(
      functions: [
        "upper": CtyFunction.upper
      ]
    ), CtyValue.string("FOO"), 0),
  ParseAndValueCase(
    "_upper(_____\"foo\"_)_", "\nupper(\n    \"foo\"\n)\n",
    HCLEvaluationContext(
      functions: [
        "upper": CtyFunction.upper
      ]
    ), CtyValue.string("FOO"), 0),
  ParseAndValueCase(
    "upper([\"foo\"]...)", "upper([\"foo\"]...)",
    HCLEvaluationContext(
      functions: [
        "upper": CtyFunction.upper
      ]
    ), CtyValue.string("FOO"), 0),
  ParseAndValueCase(
    "upper(\"foo\",_[]...)", "upper(\"foo\", []...)",
    HCLEvaluationContext(
      functions: [
        "upper": CtyFunction.upper
      ]
    ), CtyValue.string("FOO"), 0),
  ParseAndValueCase(
    "upper(\"foo\",_\"bar\")", "upper(\"foo\", \"bar\")",
    HCLEvaluationContext(
      functions: [
        "upper": CtyFunction.upper
      ]
    ), CtyValue.dynamic, 1),
  ParseAndValueCase(
    "upper([\"foo\",_\"bar\"]...)", "upper([\"foo\", \"bar\"]...)",
    HCLEvaluationContext(
      functions: [
        "upper": CtyFunction.upper
      ]
    ), CtyValue.dynamic, 1),
  ParseAndValueCase(
    "foo::upper(\"foo\")", "foo::upper(\"foo\")",
    HCLEvaluationContext(
      functions: [
        "foo::upper": CtyFunction.upper
      ]
    ), CtyValue.string("FOO"), 0),
  // spaces are non-idomatic, but valid
  ParseAndValueCase(
    "foo_::_upper(\"foo\")", "foo :: upper(\"foo\")",
    HCLEvaluationContext(
      functions: [
        "foo::upper": CtyFunction.upper
      ]
    ), CtyValue.string("FOO"), 0),
  // :: is still not a valid identifier
  ParseAndValueCase(
    "::upper(\"foo\")", "::upper(\"foo\")",
    HCLEvaluationContext(
      functions: [
        "::upper": CtyFunction.upper
      ]
    ), CtyValue.dynamic, 1),
  // missing name after ::
  ParseAndValueCase(
    "double::::upper(\"foo\")", "double::::upper(\"foo\")",
    HCLEvaluationContext(
      functions: [
        "double::::upper": CtyFunction.upper
      ]
    ), CtyValue.dynamic, 2),
  // missing name after ::
  ParseAndValueCase(
    "missing::(\"foo\")", "missing::(\"foo\")",
    HCLEvaluationContext(
      functions: [
        "missing::": CtyFunction.upper
      ]
    ), CtyValue.dynamic, 2),
  // The error names argument 1, because the indices are into the
  // arguments after the "..." expansion.
  ParseAndValueCase(
    "argerrorexpand([\"a\",_\"b\"]...)", "argerrorexpand([\"a\", \"b\"]...)",
    HCLEvaluationContext(
      functions: [
        "argerrorexpand": misbehave(variadic: true, message: "blah blah")
      ]
    ), CtyValue.dynamic, 1),
  ParseAndValueCase(
    "{\"hello\":_\"world\"}", "{\"hello\": \"world\"}", nil,
    CtyValue.object([
      "hello": CtyValue.string("world")
    ]), 0),
  ParseAndValueCase(
    "{\"hello\"_=_\"world\"}", "{\"hello\" = \"world\"}", nil,
    CtyValue.object([
      "hello": CtyValue.string("world")
    ]), 0),
  ParseAndValueCase(
    "{hello_=_\"world\"}", "{hello = \"world\"}", nil,
    CtyValue.object([
      "hello": CtyValue.string("world")
    ]), 0),
  ParseAndValueCase(
    "{hello:_\"world\"}", "{hello: \"world\"}", nil,
    CtyValue.object([
      "hello": CtyValue.string("world")
    ]), 0),
  ParseAndValueCase(
    "{true:_\"yes\"}", "{true: \"yes\"}", nil,
    CtyValue.object([
      "true": CtyValue.string("yes")
    ]), 0),
  ParseAndValueCase(
    "{false:_\"yes\"}", "{false: \"yes\"}", nil,
    CtyValue.object([
      "false": CtyValue.string("yes")
    ]), 0),
  ParseAndValueCase(
    "{null:_\"yes\"}", "{null: \"yes\"}", nil,
    CtyValue.object([
      "null": CtyValue.string("yes")
    ]), 0),
  ParseAndValueCase(
    "{15:_\"yes\"}", "{15: \"yes\"}", nil,
    CtyValue.object([
      "15": CtyValue.string("yes")
    ]), 0),
  ParseAndValueCase("{[]:_\"yes\"}", "{[]: \"yes\"}", nil, CtyValue.dynamic, 1),
  ParseAndValueCase(
    "{\"centos_7.2_ap-south-1\"_=_\"ami-abc123\"}", "{\"centos_7.2_ap-south-1\" = \"ami-abc123\"}",
    nil,
    CtyValue.object([
      "centos_7.2_ap-south-1": CtyValue.string("ami-abc123")
    ]), 0),
  // This is syntactically valid (it's similar to foo["bar"])
  // but is rejected during evaluation to force the user to be explicit
  // about which of the following interpretations they mean:
  // -{(foo.bar) = "baz"}
  // -{"foo.bar" = "baz"}
  // naked traversals as keys are allowed when analyzing an expression
  // statically so an application can define object-syntax-based
  // language constructs with looser requirements, but we reject
  // this during normal expression evaluation.
  ParseAndValueCase(
    "{foo.bar_=_\"ami-abc123\"}", "{foo.bar = \"ami-abc123\"}", nil, CtyValue.dynamic, 1),
  // A period followed by a digit parses as a legacy HIL index operator.
  // This fails to parse, so parser recovery applies.
  ParseAndValueCase(
    "{centos_7.2_ap-south-1_=_\"ami-abc123\"}", "{centos_7.2_ap-south-1 = \"ami-abc123\"}", nil,
    CtyValue.emptyObject, 1),
  ParseAndValueCase(
    "{var.greeting_=_\"world\"}", "{var.greeting = \"world\"}",
    HCLEvaluationContext(
      variables: [
        "var": CtyValue.object([
          "greeting": CtyValue.string("hello")
        ])
      ]
    ), CtyValue.dynamic, 1),
  ParseAndValueCase(
    "{(var.greeting)_=_\"world\"}", "{(var.greeting) = \"world\"}",
    HCLEvaluationContext(
      variables: [
        "var": CtyValue.object([
          "greeting": CtyValue.string("hello")
        ])
      ]
    ),
    CtyValue.object([
      "hello": CtyValue.string("world")
    ]), 0),
  // Marked values as object keys
  ParseAndValueCase(
    "{(var.greeting)_=_\"world\",_\"goodbye\"_=_\"earth\"}",
    "{(var.greeting) = \"world\", \"goodbye\" = \"earth\"}",
    HCLEvaluationContext(
      variables: [
        "var": CtyValue.object([
          "greeting": CtyValue.string("hello").marked("marked")
        ])
      ]
    ),
    CtyValue.object([
      "hello": CtyValue.string("world"),
      "goodbye": CtyValue.string("earth"),
    ]).marked("marked"), 0),
  ParseAndValueCase(
    "{\"${var.greeting}\"_=_\"world\"}", "{\"${var.greeting}\" = \"world\"}",
    HCLEvaluationContext(
      variables: [
        "var": CtyValue.object([
          "greeting": CtyValue.string("hello")
        ])
      ]
    ),
    CtyValue.object([
      "hello": CtyValue.string("world")
    ]), 0),
  ParseAndValueCase(
    "{\"hello\"_=_\"world\",_\"goodbye\"_=_\"cruel_world\"}",
    "{\"hello\" = \"world\", \"goodbye\" = \"cruel world\"}", nil,
    CtyValue.object([
      "hello": CtyValue.string("world"),
      "goodbye": CtyValue.string("cruel world"),
    ]), 0),
  ParseAndValueCase(
    "{___\"hello\"_=_\"world\"_}", "{\n  \"hello\" = \"world\"\n}", nil,
    CtyValue.object([
      "hello": CtyValue.string("world")
    ]), 0),
  ParseAndValueCase(
    "{___\"hello\"_=_\"world\"___\"goodbye\"_=_\"cruel_world\"_}",
    "{\n  \"hello\" = \"world\"\n  \"goodbye\" = \"cruel world\"\n}", nil,
    CtyValue.object([
      "hello": CtyValue.string("world"),
      "goodbye": CtyValue.string("cruel world"),
    ]), 0),
  ParseAndValueCase(
    "{___\"hello\"_=_\"world\",___\"goodbye\"_=_\"cruel_world\"_}",
    "{\n  \"hello\" = \"world\",\n  \"goodbye\" = \"cruel world\"\n}", nil,
    CtyValue.object([
      "hello": CtyValue.string("world"),
      "goodbye": CtyValue.string("cruel world"),
    ]), 0),
  ParseAndValueCase(
    "{___\"hello\"_=_\"world\",___\"goodbye\"_=_\"cruel_world\",_}",
    "{\n  \"hello\" = \"world\",\n  \"goodbye\" = \"cruel world\",\n}", nil,
    CtyValue.object([
      "hello": CtyValue.string("world"),
      "goodbye": CtyValue.string("cruel world"),
    ]), 0),
  ParseAndValueCase(
    "{for_k,_v_in_{hello:_\"world\"}:_k_=>_v_if_k_==_\"hello\"}",
    "{for k, v in {hello: \"world\"}: k => v if k == \"hello\"}", nil,
    CtyValue.object([
      "hello": CtyValue.string("world")
    ]), 0),
  ParseAndValueCase(
    "{for_k,_v_in_{hello:_\"world\"}:_upper(k)_=>_upper(v)_if_k_==_\"hello\"}",
    "{for k, v in {hello: \"world\"}: upper(k) => upper(v) if k == \"hello\"}",
    HCLEvaluationContext(
      functions: [
        "upper": CtyFunction.upper
      ]
    ),
    CtyValue.object([
      "HELLO": CtyValue.string("WORLD")
    ]), 0),
  ParseAndValueCase(
    "{for_k,_v_in_[\"world\"]:_k_=>_v_if_k_==_0}", "{for k, v in [\"world\"]: k => v if k == 0}",
    nil,
    CtyValue.object([
      "0": CtyValue.string("world")
    ]), 0),
  ParseAndValueCase(
    "{for_v_in_[\"world\"]:_v_=>_v}", "{for v in [\"world\"]: v => v}", nil,
    CtyValue.object([
      "world": CtyValue.string("world")
    ]), 0),
  ParseAndValueCase(
    "{for_k,_v_in_{hello:_\"world\"}:_k_=>_v_if_k_==_\"foo\"}",
    "{for k, v in {hello: \"world\"}: k => v if k == \"foo\"}", nil, CtyValue.emptyObject, 0),
  ParseAndValueCase(
    "{for_k,_v_in_{hello:_\"world\"}:_5_=>_v}", "{for k, v in {hello: \"world\"}: 5 => v}", nil,
    CtyValue.object([
      "5": CtyValue.string("world")
    ]), 0),
  ParseAndValueCase(
    "{for_k,_v_in_{hello:_\"world\"}:_[]_=>_v}", "{for k, v in {hello: \"world\"}: [] => v}", nil,
    CtyValue.dynamic, 1),
  ParseAndValueCase(
    "{for_k,_v_in_{hello:_\"world\"}:_k_=>_k_if_k_==_\"hello\"}",
    "{for k, v in {hello: \"world\"}: k => k if k == \"hello\"}", nil,
    CtyValue.object([
      "hello": CtyValue.string("hello")
    ]), 0),
  ParseAndValueCase(
    "{for_k,_v_in_{hello:_\"world\"}:_k_=>_foo}", "{for k, v in {hello: \"world\"}: k => foo}",
    HCLEvaluationContext(
      variables: [
        "foo": CtyValue.string("foo")
      ]
    ),
    CtyValue.object([
      "hello": CtyValue.string("foo")
    ]), 0),
  ParseAndValueCase(
    "[for_k,_v_in_{hello:_\"world\"}:_\"${k}=${v}\"]",
    "[for k, v in {hello: \"world\"}: \"${k}=${v}\"]", nil,
    CtyValue.tuple([
      CtyValue.string("hello=world")
    ]), 0),
  ParseAndValueCase(
    "[for_k,_v_in_{hello:_\"world\"}:_k_=>_v]", "[for k, v in {hello: \"world\"}: k => v]", nil,
    CtyValue.object([
      "hello": CtyValue.string("world")
    ]), 1),
  ParseAndValueCase(
    "{for_v_in_{hello:_\"world\"}:_v}", "{for v in {hello: \"world\"}: v}", nil,
    CtyValue.tuple([
      CtyValue.string("world")
    ]), 1),
  ParseAndValueCase(
    "{for_i,_v_in_[\"a\",_\"b\",_\"c\",_\"b\",_\"d\"]:_v_=>_i...}",
    "{for i, v in [\"a\", \"b\", \"c\", \"b\", \"d\"]: v => i...}", nil,
    CtyValue.object([
      "a": CtyValue.tuple([
        CtyValue.number(0)
      ]),
      "b": CtyValue.tuple([
        CtyValue.number(1),
        CtyValue.number(3),
      ]),
      "c": CtyValue.tuple([
        CtyValue.number(2)
      ]),
      "d": CtyValue.tuple([
        CtyValue.number(4)
      ]),
    ]), 0),
  ParseAndValueCase(
    "{for_i,_v_in_[\"a\",_\"b\",_\"c\",_\"b\",_\"d\"]:_v_=>_i..._if_i_<=_2}",
    "{for i, v in [\"a\", \"b\", \"c\", \"b\", \"d\"]: v => i... if i <= 2}", nil,
    CtyValue.object([
      "a": CtyValue.tuple([
        CtyValue.number(0)
      ]),
      "b": CtyValue.tuple([
        CtyValue.number(1)
      ]),
      "c": CtyValue.tuple([
        CtyValue.number(2)
      ]),
    ]), 0),
  ParseAndValueCase(
    "{for_i,_v_in_[\"a\",_\"b\",_\"c\",_\"b\",_\"d\"]:_v_=>_i}",
    "{for i, v in [\"a\", \"b\", \"c\", \"b\", \"d\"]: v => i}", nil,
    CtyValue.object([
      "a": CtyValue.number(0),
      "b": CtyValue.number(1),
      "c": CtyValue.number(2),
      "d": CtyValue.number(4),
    ]), 1),
  ParseAndValueCase(
    "[for_v_in_{hello:_\"world\"}:_v...]", "[for v in {hello: \"world\"}: v...]", nil,
    CtyValue.tuple([
      CtyValue.string("world")
    ]), 1),
  ParseAndValueCase("[for_v_in_\"hello\":_v]", "[for v in \"hello\": v]", nil, CtyValue.dynamic, 1),
  ParseAndValueCase(
    "[for_v_in_[\"a\",_\"b\"]:_v_if_unkbool]", "[for v in [\"a\", \"b\"]: v if unkbool]",
    HCLEvaluationContext(
      variables: [
        "unkbool": CtyValue.unknown(CtyType.bool)
      ]
    ), CtyValue.dynamic, 0),
  ParseAndValueCase(
    "[for_v_in_[\"a\",_\"b\"]:_v_if_nullbool]", "[for v in [\"a\", \"b\"]: v if nullbool]",
    HCLEvaluationContext(
      variables: [
        "nullbool": CtyValue.null(CtyType.bool)
      ]
    ), CtyValue.dynamic, 1),
  ParseAndValueCase(
    "[for_v_in_[\"a\",_\"b\"]:_v_if_dyn]", "[for v in [\"a\", \"b\"]: v if dyn]",
    HCLEvaluationContext(
      variables: [
        "dyn": CtyValue.dynamic
      ]
    ), CtyValue.dynamic, 0),
  ParseAndValueCase(
    "[for_v_in_[\"a\",_\"b\"]:_v_if_unknum]", "[for v in [\"a\", \"b\"]: v if unknum]",
    HCLEvaluationContext(
      variables: [
        "unknum": CtyValue.unknown(CtyType.list(CtyType.number))
      ]
    ), CtyValue.dynamic, 1),
  ParseAndValueCase(
    "[for_i,_v_in_[\"a\",_\"b\"]:_v_if_i_+_i]", "[for i, v in [\"a\", \"b\"]: v if i + i]", nil,
    CtyValue.dynamic, 1),
  ParseAndValueCase(
    "[for_v_in_[\"a\",_\"b\"]:_unkstr]", "[for v in [\"a\", \"b\"]: unkstr]",
    HCLEvaluationContext(
      variables: [
        "unkstr": CtyValue.unknown(CtyType.string)
      ]
    ),
    CtyValue.tuple([
      CtyValue.unknown(CtyType.string),
      CtyValue.unknown(CtyType.string),
    ]), 0),
  ParseAndValueCase(
    "[for_x_in_things:_x_if_x_!=_\"\"]", "[for x in things: x if x != \"\"]",
    HCLEvaluationContext(
      variables: [
        "things": CtyValue.list([
          CtyValue.string("a"),
          CtyValue.string("b"),
          CtyValue.string(""),
          CtyValue.string("c"),
        ]).marked("sensitive")
      ]
    ),
    CtyValue.tuple([
      CtyValue.string("a"),
      CtyValue.string("b"),
      CtyValue.string("c"),
    ]).marked("sensitive"), 0),
  // Mark object if keys include marked values, members retain
  // their original marks in their values
  // Check for double-marking when a key val has a duplicate mark
  ParseAndValueCase(
    "{for_v_in_things:_v_=>_\"${v}-friend\"}", "{for v in things: v => \"${v}-friend\"}",
    HCLEvaluationContext(
      variables: [
        "things": CtyValue.map([
          "a": CtyValue.string("rosie").marked("marked"),
          "b": CtyValue.string("robin"),

          "c": CtyValue.string("rowan").marked("marked"),
          "d": CtyValue.string("ruben").marked("also-marked"),
        ])
      ]
    ),
    CtyValue.object([
      "rosie": CtyValue.string("rosie-friend").marked("marked"),
      "robin": CtyValue.string("robin-friend"),
      "rowan": CtyValue.string("rowan-friend").marked("marked"),
      "ruben": CtyValue.string("ruben-friend").marked("also-marked"),
    ]).withMarks(CtyValueMarks("marked", "also-marked")), 0),
  ParseAndValueCase(
    "{for_v_in_things:_v_=>_\"${v}-friend\"}#01", "{for v in things: v => \"${v}-friend\"}",
    HCLEvaluationContext(
      variables: [
        "things": CtyValue.map([
          "a": CtyValue.string("rosie").marked("marked"),
          "b": CtyValue.string("robin"),
        ]).marked("marks")
      ]
    ),
    CtyValue.object([
      "rosie": CtyValue.string("rosie-friend").marked("marked"),
      "robin": CtyValue.string("robin-friend"),
    ]).withMarks(CtyValueMarks("marked", "marks")), 0),
  ParseAndValueCase(
    "[{name:_\"Steve\"},_{name:_\"Ermintrude\"}].*.name",
    "[{name: \"Steve\"}, {name: \"Ermintrude\"}].*.name", nil,
    CtyValue.tuple([
      CtyValue.string("Steve"),
      CtyValue.string("Ermintrude"),
    ]), 0),
  ParseAndValueCase(
    "{name:_\"Steve\"}.*.name", "{name: \"Steve\"}.*.name", nil,
    CtyValue.tuple([
      CtyValue.string("Steve")
    ]), 0),
  ParseAndValueCase(
    "{name:_\"Steve\"}[*].name", "{name: \"Steve\"}[*].name", nil,
    CtyValue.tuple([
      CtyValue.string("Steve")
    ]), 0),
  ParseAndValueCase(
    "[\"hello\",_\"goodbye\"].*", "[\"hello\", \"goodbye\"].*", nil,
    CtyValue.tuple([
      CtyValue.string("hello"),
      CtyValue.string("goodbye"),
    ]), 0),
  ParseAndValueCase(
    "\"hello\".*", "\"hello\".*", nil,
    CtyValue.tuple([
      CtyValue.string("hello")
    ]), 0),
  ParseAndValueCase(
    "[[\"hello\"],_[\"world\",_\"unused\"]].*.0", "[[\"hello\"], [\"world\", \"unused\"]].*.0", nil,
    CtyValue.tuple([
      CtyValue.string("hello"),
      CtyValue.string("world"),
    ]), 0),
  ParseAndValueCase(
    "[[{name:\"foo\"}],_[{name:\"bar\"},_{name:\"baz\"}]].*.0.name",
    "[[{name:\"foo\"}], [{name:\"bar\"}, {name:\"baz\"}]].*.0.name", nil,
    CtyValue.tuple([
      CtyValue.string("foo"),
      CtyValue.string("bar"),
    ]), 0),
  ParseAndValueCase(
    "[[[{name:\"foo\"}]],_[[{name:\"bar\"}],_[{name:\"baz\"}]]].*.0.0.name",
    "[[[{name:\"foo\"}]], [[{name:\"bar\"}], [{name:\"baz\"}]]].*.0.0.name", nil,
    CtyValue.tuple([
      CtyValue.dynamic,
      CtyValue.dynamic,
    ]), 1),
  // For an "attribute-only" splat, an index operator applies to
  // the splat result as a whole, rather than being incorporated
  // into the splat traversal itself.
  ParseAndValueCase(
    "[{name:_\"Steve\"},_{name:_\"Ermintrude\"}].*.name[0]",
    "[{name: \"Steve\"}, {name: \"Ermintrude\"}].*.name[0]", nil, CtyValue.string("Steve"), 0),
  // For a "full" splat, an index operator is consumed as part
  // of the splat's traversal.
  ParseAndValueCase(
    "[{names:_[\"Steve\"]},_{names:_[\"Ermintrude\"]}][*].names[0]",
    "[{names: [\"Steve\"]}, {names: [\"Ermintrude\"]}][*].names[0]", nil,
    CtyValue.tuple([CtyValue.string("Steve"), CtyValue.string("Ermintrude")]), 0),
  // Another "full" splat, this time with the index first.
  ParseAndValueCase(
    "[[{name:_\"Steve\"}],_[{name:_\"Ermintrude\"}]][*][0].name",
    "[[{name: \"Steve\"}], [{name: \"Ermintrude\"}]][*][0].name", nil,
    CtyValue.tuple([CtyValue.string("Steve"), CtyValue.string("Ermintrude")]), 0),
  // Full splats can nest, which produces nested tuples.
  ParseAndValueCase(
    "[[{name:_\"Steve\"}],_[{name:_\"Ermintrude\"}]][*][*].name",
    "[[{name: \"Steve\"}], [{name: \"Ermintrude\"}]][*][*].name", nil,
    CtyValue.tuple([
      CtyValue.tuple([CtyValue.string("Steve")]),
      CtyValue.tuple([CtyValue.string("Ermintrude")]),
    ]), 0),
  ParseAndValueCase(
    "[[\"hello\"],_[\"goodbye\"]].*.*", "[[\"hello\"], [\"goodbye\"]].*.*", nil,
    CtyValue.tuple([
      CtyValue.tuple([CtyValue.string("hello")]),
      CtyValue.tuple([CtyValue.string("goodbye")]),
    ]), 1),
  ParseAndValueCase("[\"hello\"][0]", "[\"hello\"][0]", nil, CtyValue.string("hello"), 0),
  ParseAndValueCase("[\"hello\"].0", "[\"hello\"].0", nil, CtyValue.string("hello"), 0),
  ParseAndValueCase("[[\"hello\"]].0.0", "[[\"hello\"]].0.0", nil, CtyValue.dynamic, 1),
  ParseAndValueCase(
    "[{greeting_=_\"hello\"}].0.greeting", "[{greeting = \"hello\"}].0.greeting", nil,
    CtyValue.string("hello"), 0),
  ParseAndValueCase(
    "[\"hello\"][negate(0)]", "[\"hello\"][negate(0)]",
    HCLEvaluationContext(
      functions: [
        "negate": CtyFunction.negate
      ]
    ), CtyValue.string("hello"), 0),
  // key gets converted to number
  ParseAndValueCase("[\"hello\"][\"0\"]", "[\"hello\"][\"0\"]", nil, CtyValue.string("hello"), 0),
  // index is a variable to force IndexExpression instead of traversal
  ParseAndValueCase(
    "[\"boop\"].foo[index]", "[\"boop\"].foo[index]",
    HCLEvaluationContext(
      variables: [
        "index": CtyValue.number(0)
      ]
    ), CtyValue.dynamic, 1),
  ParseAndValueCase(
    "foo[\"baz\"]", "foo[\"baz\"]",
    HCLEvaluationContext(
      variables: [
        "foo": CtyValue.object([
          "baz": CtyValue.string("hello")
        ])
      ]
    ), CtyValue.string("hello"), 0),
  ParseAndValueCase(
    "_<<EOT_Foo_Bar_Baz_EOT_", "\n<<EOT\nFoo\nBar\nBaz\nEOT\n", nil,
    CtyValue.string("Foo\nBar\nBaz\n"), 0),
  ParseAndValueCase(
    "_<<EOT_Foo_${bar}_Baz_EOT_", "\n<<EOT\nFoo\n${bar}\nBaz\nEOT\n",
    HCLEvaluationContext(
      variables: [
        "bar": CtyValue.string("Bar")
      ]
    ), CtyValue.string("Foo\nBar\nBaz\n"), 0),
  ParseAndValueCase(
    "_<<EOT_Foo_%{for_x_in_bars}${x}%{endfor}_Baz_EOT_",
    "\n<<EOT\nFoo\n%{for x in bars}${x}%{endfor}\nBaz\nEOT\n",
    HCLEvaluationContext(
      variables: [
        "bars": CtyValue.list([
          CtyValue.string("Bar"),
          CtyValue.string("Bar"),
          CtyValue.string("Bar"),
        ])
      ]
    ), CtyValue.string("Foo\nBarBarBar\nBaz\n"), 0),
  ParseAndValueCase(
    "[___<<EOT___Foo___Bar___Baz___EOT_]_", "[\n  <<EOT\n  Foo\n  Bar\n  Baz\n  EOT\n]\n", nil,
    CtyValue.tuple([CtyValue.string("  Foo\n  Bar\n  Baz\n")]), 0),
  ParseAndValueCase(
    "[___<<-EOT___Foo___Bar___Baz___EOT_]_", "[\n  <<-EOT\n  Foo\n  Bar\n  Baz\n  EOT\n]\n", nil,
    CtyValue.tuple([CtyValue.string("Foo\nBar\nBaz\n")]), 0),
  ParseAndValueCase(
    "[___<<-EOT___Foo_____Bar_____Baz___EOT_]_", "[\n  <<-EOT\n  Foo\n    Bar\n    Baz\n  EOT\n]\n",
    nil, CtyValue.tuple([CtyValue.string("Foo\n  Bar\n  Baz\n")]), 0),
  ParseAndValueCase(
    "[___<<-EOT_____Foo___Bar_____Baz___EOT_]_", "[\n  <<-EOT\n    Foo\n  Bar\n    Baz\n  EOT\n]\n",
    nil, CtyValue.tuple([CtyValue.string("  Foo\nBar\n  Baz\n")]), 0),
  // Spaces in the interpolation result don't affect the outcome
  ParseAndValueCase(
    "[___<<-EOT_____Foo___${bar}_____Baz_____EOT_]_",
    "[\n  <<-EOT\n    Foo\n  ${bar}\n    Baz\n    EOT\n]\n",
    HCLEvaluationContext(
      variables: [
        "bar": CtyValue.string("  Bar")

      ]
    ), CtyValue.tuple([CtyValue.string("  Foo\n  Bar\n  Baz\n")]), 0),
  ParseAndValueCase(
    "[___<<EOT___Foo____Bar____Baz___EOT_]_", "[\n  <<EOT\n  Foo\n\n  Bar\n\n  Baz\n  EOT\n]\n",
    nil, CtyValue.tuple([CtyValue.string("  Foo\n\n  Bar\n\n  Baz\n")]), 0),
  ParseAndValueCase(
    "[___<<-EOT___Foo____Bar____Baz___EOT_]_", "[\n  <<-EOT\n  Foo\n\n  Bar\n\n  Baz\n  EOT\n]\n",
    nil, CtyValue.tuple([CtyValue.string("Foo\n\nBar\n\nBaz\n")]), 0),
  ParseAndValueCase(
    "unk[\"baz\"]", "unk[\"baz\"]",
    HCLEvaluationContext(
      variables: [
        "unk": CtyValue.unknown(CtyType.string)
      ]
    ), CtyValue.dynamic, 1),
  // we know it's a map of string
  ParseAndValueCase(
    "unk[\"boop\"]", "unk[\"boop\"]",
    HCLEvaluationContext(
      variables: [
        "unk": CtyValue.unknown(CtyType.map(CtyType.string))
      ]
    ), CtyValue.unknown(CtyType.string), 0),
  // don't know what it is yet
  ParseAndValueCase(
    "dyn[\"boop\"]", "dyn[\"boop\"]",
    HCLEvaluationContext(
      variables: [
        "dyn": CtyValue.dynamic
      ]
    ), CtyValue.dynamic, 0),
  ParseAndValueCase(
    "nullstr_==_\"foo\"", "nullstr == \"foo\"",
    HCLEvaluationContext(
      variables: [
        "nullstr": CtyValue.null(CtyType.string)
      ]
    ), CtyValue.false, 0),
  ParseAndValueCase(
    "\"\"_==_nulldyn", "\"\" == nulldyn",
    HCLEvaluationContext(
      variables: [
        "nulldyn": CtyValue.null(CtyType.dynamic)
      ]
    ), CtyValue.false, 0),
  ParseAndValueCase(
    "true_?_[\"a\",_\"b\"]_:_null", "true ? [\"a\", \"b\"] : null", nil,
    CtyValue.tuple([CtyValue.string("a"), CtyValue.string("b")]), 0),
  ParseAndValueCase(
    "true_?_null:_[\"a\",_\"b\"]", "true ? null: [\"a\", \"b\"]", nil,
    CtyValue.null(CtyType.tuple([CtyType.string, CtyType.string])), 0),
  ParseAndValueCase(
    "false_?_[\"a\",_\"b\"]_:_null", "false ? [\"a\", \"b\"] : null", nil,
    CtyValue.null(CtyType.tuple([CtyType.string, CtyType.string])), 0),
  ParseAndValueCase(
    "false_?_null:_[\"a\",_\"b\"]", "false ? null: [\"a\", \"b\"]", nil,
    CtyValue.tuple([CtyValue.string("a"), CtyValue.string("b")]), 0),
  ParseAndValueCase(
    "false_?_var:_{a_=_\"b\"}", "false ? var: {a = \"b\"}",
    HCLEvaluationContext(
      variables: [
        "var": CtyValue.dynamic
      ]
    ),
    CtyValue.object([
      "a": CtyValue.string("b")
    ]), 0),
  ParseAndValueCase(
    "true_?_[\"a\",_\"b\"]:_var", "true ? [\"a\", \"b\"]: var",
    HCLEvaluationContext(
      variables: [
        "var": CtyValue.unknown(CtyType.dynamic)
      ]
    ),
    CtyValue.tuple([
      CtyValue.string("a"),
      CtyValue.string("b"),
    ]), 0),
  ParseAndValueCase(
    "false_?_[\"a\",_\"b\"]:_var", "false ? [\"a\", \"b\"]: var",
    HCLEvaluationContext(
      variables: [
        "var": CtyValue.dynamic
      ]
    ), CtyValue.dynamic, 0),
  ParseAndValueCase(
    "false_?_[\"a\",_\"b\"]:_var#01", "false ? [\"a\", \"b\"]: var",
    HCLEvaluationContext(
      variables: [
        "var": CtyValue.unknown(CtyType.dynamic)
      ]
    ), CtyValue.dynamic, 0),
  ParseAndValueCase(
    "test_?_sensitiveString_:_\"\"", "test ? sensitiveString : \"\"",
    HCLEvaluationContext(
      variables: [
        "test": CtyValue.unknown(CtyType.bool),
        "sensitiveString": CtyValue.string("test").marked("sensitive"),
      ],
      functions: [:]
    ), CtyValue.unknown(CtyType.string).refinedAsNotNull().marked("sensitive"), 0),
  ParseAndValueCase(
    "\"hello_`backtick`_world\"", "\"hello `backtick` world\"", nil,
    CtyValue.string("hello `backtick` world"), 0),
  ParseAndValueCase(
    "{___for_k,_v_in_{hello:_\"world\"}:_k_=>_v_}",
    "{\n  for k, v in {hello: \"world\"}:\nk => v\n}", nil,
    CtyValue.object(["hello": CtyValue.string("world")]), 0),
  // This one is different than the previous because the extra level of
  // object constructor causes the inner for expression to begin parsing
  // in newline-sensitive mode, which it must then properly disable in
  // order to peek the "for" keyword.
  ParseAndValueCase(
    "{___a_=_{___for_k,_v_in_{hello:_\"world\"}:_k_=>_v___}_}",
    "{\n  a = {\n  for k, v in {hello: \"world\"}:\nk => v\n  }\n}", nil,
    CtyValue.object(["a": CtyValue.object(["hello": CtyValue.string("world")])]), 0),
]

@Suite struct HCLSyntaxExpressionTests {
  @Test(
    "TestExpressionParseAndValue",
    arguments: parseAndValueCases + operatorCases + collectionCases + templateCases)
  func parseAndValue(_ test: ParseAndValueCase) {
    let (expression, parseDiagnostics) = HCLSyntax.parseExpression(
      Array(test.input.utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
    ).pair
    let (got, valueDiagnostics) = expression.evaluate(in: test.context).pair
    #expect(
      parseDiagnostics.count + valueDiagnostics.count == test.diagnosticCount,
      "\(parseDiagnostics) \(valueDiagnostics)")
    #expect(got == test.want, "wrong result \(got.debugDescription)")
  }

  @Test("TestParseExpression_traversalsAndSplats", arguments: traversalsAndSplatsCases)
  func traversalsAndSplats(_ test: ParseCase<any HCLSyntax.Expression>) {
    let (got, diagnostics) = HCLSyntax.parseExpression(
      Array(test.input.utf8), filename: "", start: .initial
    ).pair
    #expect(!diagnostics.hasErrors, "\(diagnostics)")
    #expect(dumpTree(got) == dumpTree(test.want))
  }

  // A diagnostic of an evaluation names the expression and the
  // context, and a relative traversal evaluates its source.
  @Test func evaluationDiagnostics() throws {
    let context = HCLEvaluationContext(variables: ["foo": .string("hello")])
    let (scope, _) = HCLSyntax.parseExpression(Array("foo.bar".utf8), filename: "f").pair
    let (_, scopeDiagnostics) = scope.evaluate(in: context).pair
    let scopeDiagnostic = try #require(scopeDiagnostics.first)
    #expect(scopeDiagnostic.summary == "Unsupported attribute")
    #expect(scopeDiagnostic.expression as? HCLSyntax.ScopeTraversalExpression === scope)
    #expect(scopeDiagnostic.evaluationContext?.variables?["foo"] == .string("hello"))

    let (relative, parseDiagnostics) = HCLSyntax.parseExpression(
      Array("(foo).bar".utf8), filename: "f"
    ).pair
    #expect(parseDiagnostics.isEmpty)
    let relativeTraversal = try #require(relative as? HCLSyntax.RelativeTraversalExpression)
    #expect(relativeTraversal.source is HCLSyntax.ParenthesizedExpression)
    #expect(relativeTraversal.startRange == relativeTraversal.range)
    let (value, relativeDiagnostics) = relative.evaluate(in: context).pair
    #expect(value == .dynamic)
    #expect(relativeDiagnostics.count == 1)
    #expect(
      relativeDiagnostics.first?.expression as? HCLSyntax.RelativeTraversalExpression === relative)

    // An error in the source keeps the expression of the source.
    let (_, sourceDiagnostics) = relative.evaluate(in: HCLEvaluationContext(variables: [:])).pair
    #expect(sourceDiagnostics.map(\.summary) == ["Unknown variable"])
    #expect(sourceDiagnostics.first?.expression is HCLSyntax.ScopeTraversalExpression)
  }

  // The variables of an expression, and the value of a syntax
  // error expression.
  @Test func variablesAndSyntaxErrors() throws {
    let (expression, _) = HCLSyntax.parseExpression(Array("((a.b)).c[0]".utf8), filename: "").pair
    #expect(expression.variables.map(\.rootName) == ["a"])
    #expect(expression.variables.first?.path.count == 1)
    #expect(HCLSyntax.LiteralValueExpression(value: .true).variables.isEmpty)
    let (parentheses, _) = HCLSyntax.parseExpression(Array("((a.b))".utf8), filename: "").pair
    #expect(parentheses.startRange.start.byte == 2)

    let (error, diagnostics) = HCLSyntax.parseExpression(Array("a.".utf8), filename: "").pair
    let syntaxError = try #require(error as? HCLSyntax.SyntaxErrorExpression)
    #expect(diagnostics.map(\.summary) == ["Invalid attribute name"])
    let (value, valueDiagnostics) = syntaxError.evaluate().pair
    #expect(value == .dynamic)
    #expect(valueDiagnostics.map(\.summary) == ["Invalid attribute name"])
    #expect(syntaxError.variables.isEmpty)
  }

  // A part of a tree that a caller still holds lives on after
  // the release of the rest of the tree.
  @Test func sharedSubtreeOutlivesTree() throws {
    var block: HCLBlock?
    do {
      let (file, _) = HCLSyntax.parseConfiguration(
        Array("a {\n  b {\n    x = y\n  }\n}\n".utf8), filename: ""
      ).pair
      let schema = HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "a")])
      block = file.body.content(matching: schema).value.blocks.first
    }
    let inner = try #require(block?.body as? HCLSyntax.Body)
    #expect(inner.blocks.first?.type == "b")
    let attribute = try #require(inner.blocks.first?.body.attributes["x"])
    #expect(attribute.expression.variables.map(\.rootName) == ["y"])
  }
}

/// The truth table of all the boolean expressions of two and three parts,
/// with parenthesized forms where the precedence matters.
private let allBoolExpressions: [(String, CtyValue)] = [
  ("true && true", .true),
  ("true || true", .true),
  ("true && false", .false),
  ("true || false", .true),
  ("true && unknown", .dynamic),
  ("true || unknown", .true),
  ("false && true", .false),
  ("false || true", .true),
  ("false && false", .false),
  ("false || false", .false),
  ("false && unknown", .false),
  ("false || unknown", .dynamic),
  ("unknown && true", .dynamic),
  ("unknown || true", .true),
  ("unknown && false", .false),
  ("unknown || false", .dynamic),
  ("unknown && unknown", .dynamic),
  ("unknown || unknown", .dynamic),
  ("true && true && true", .true),
  ("true || true && true", .true),
  ("true || true || true", .true),
  ("true && true || true", .true),
  ("true && true && false", .false),
  ("true || true && false", .true),
  ("true || true || false", .true),
  ("true && true || false", .true),
  ("true && true && unknown", .dynamic),
  ("true || true && unknown", .true),
  ("true || true || unknown", .true),
  ("true && true || unknown", .true),
  ("true && false && true", .false),
  ("true || false && true", .true),
  ("true || false || true", .true),
  ("true && false || true", .true),
  ("true && false && false", .false),
  ("true || false && false", .true),
  ("true || false || false", .true),
  ("true && false || false", .false),
  ("true && false && unknown", .false),
  ("true || false && unknown", .true),
  ("true || false || unknown", .true),
  ("true && false || unknown", .dynamic),
  ("true && unknown && true", .dynamic),
  ("true || unknown && true", .true),
  ("true || unknown || true", .true),
  ("true && unknown || true", .true),
  ("true && unknown && false", .false),
  ("true || unknown && false", .true),
  ("true || unknown || false", .true),
  ("true && unknown || false", .dynamic),
  ("true && unknown && unknown", .dynamic),
  ("true || unknown && unknown", .true),
  ("true || unknown || unknown", .true),
  ("true && unknown || unknown", .dynamic),
  ("false && true && true", .false),
  ("false || true && true", .true),
  ("false || true || true", .true),
  ("false && true || true", .true),
  ("(false && true) || true", .true),
  ("false && true && false", .false),
  ("false || true && false", .false),
  ("false || true || false", .true),
  ("false && true || false", .false),
  ("false && true && unknown", .false),
  ("false || true && unknown", .dynamic),
  ("false || true || unknown", .true),
  ("false && true || unknown", .dynamic),
  ("(false && true) || unknown", .dynamic),
  ("false && false && true", .false),
  ("false || false && true", .false),
  ("false || false || true", .true),
  ("false && false || true", .true),
  ("false && false && false", .false),
  ("false || false && false", .false),
  ("false || false || false", .false),
  ("false && false || false", .false),
  ("false && false && unknown", .false),
  ("false || false && unknown", .false),
  ("false || false || unknown", .dynamic),
  ("false && false || unknown", .dynamic),
  ("(false && false) || unknown", .dynamic),
  ("false && unknown && true", .false),
  ("false || unknown && true", .dynamic),
  ("false || unknown || true", .true),
  ("false && unknown || true", .true),
  ("(false && unknown) || true", .true),
  ("false && unknown && false", .false),
  ("false || unknown && false", .false),
  ("false || unknown || false", .dynamic),
  ("false && unknown || false", .false),
  ("false && unknown && unknown", .false),
  ("false || unknown && unknown", .dynamic),
  ("false || unknown || unknown", .dynamic),
  ("false && unknown || unknown", .dynamic),
  ("(false && unknown) || unknown", .dynamic),
  ("unknown && true && true", .dynamic),
  ("unknown || true && true", .true),
  ("unknown || true || true", .true),
  ("unknown && true || true", .true),
  ("unknown && true && false", .false),
  ("unknown || true && false", .dynamic),
  ("unknown || (true && false)", .dynamic),
  ("unknown || true || false", .true),
  ("unknown && true || false", .dynamic),
  ("unknown && true && unknown", .dynamic),
  ("unknown || true && unknown", .dynamic),
  ("unknown || true || unknown", .true),
  ("unknown && true || unknown", .dynamic),
  ("unknown && false && true", .false),
  ("unknown || false && true", .dynamic),
  ("unknown || false || true", .true),
  ("unknown && false || true", .true),
  ("(unknown && false) || true", .true),
  ("unknown && false && false", .false),
  ("unknown || false && false", .dynamic),
  ("unknown || false || false", .dynamic),
  ("unknown && false || false", .false),
  ("unknown && false && unknown", .false),
  ("unknown || false && unknown", .dynamic),
  ("unknown || false || unknown", .dynamic),
  ("unknown && false || unknown", .dynamic),
  ("unknown && unknown && true", .dynamic),
  ("unknown || unknown && true", .dynamic),
  ("unknown || unknown || true", .true),
  ("unknown && unknown || true", .true),
  ("unknown && unknown && false", .false),
  ("unknown || unknown && false", .dynamic),
  ("unknown || unknown || false", .dynamic),
  ("unknown && unknown || false", .dynamic),
  ("unknown && unknown && unknown", .dynamic),
  ("unknown || unknown && unknown", .dynamic),
  ("unknown || unknown || unknown", .dynamic),
  ("unknown && unknown || unknown", .dynamic),
]

struct ErrorMessageCase: Sendable, CustomTestStringConvertible {
  var input: String
  var context: HCLEvaluationContext?
  var summary: String
  var detail: String

  init(_ input: String, _ context: HCLEvaluationContext?, _ summary: String, _ detail: String) {
    self.input = input
    self.context = context
    self.summary = summary
    self.detail = detail
  }

  var testDescription: String { input }
}

private let errorMessageCases: [ErrorMessageCase] = try! [
  // Inconsistent result types of conditional expressions.
  ErrorMessageCase(
    "true ? 1 : true", nil, "Inconsistent conditional result types",
    "The true and false result expressions must have consistent types. The 'true' value is number, but the 'false' value is bool."
  ),
  ErrorMessageCase(
    "true ? [1] : [true]", nil, "Inconsistent conditional result types",
    "The true and false result expressions must have consistent types. Type mismatch for tuple element 0: The 'true' value is number, but the 'false' value is bool."
  ),
  ErrorMessageCase(
    "true ? [1] : [1, true]", nil, "Inconsistent conditional result types",
    "The true and false result expressions must have consistent types. The 'true' tuple has length 1, but the 'false' tuple has length 2."
  ),
  ErrorMessageCase(
    "true ? { a = 1 } : { a = true }", nil, "Inconsistent conditional result types",
    "The true and false result expressions must have consistent types. Type mismatch for object attribute \"a\": The 'true' value is number, but the 'false' value is bool."
  ),
  ErrorMessageCase(
    "true ? { a = true, b = 1 } : { a = true }", nil, "Inconsistent conditional result types",
    "The true and false result expressions must have consistent types. The 'true' value includes object attribute \"b\", which is absent in the 'false' value."
  ),
  ErrorMessageCase(
    "true ? { a = true } : { a = true, b = 1 }", nil, "Inconsistent conditional result types",
    "The true and false result expressions must have consistent types. The 'false' value includes object attribute \"b\", which is absent in the 'true' value."
  ),
  // Automatic conversions of collections that fail. HCL and cty unify
  // tuples into lists, so the element types mix bools and numbers, which
  // have no common type.
  ErrorMessageCase(
    "true ? listOf2Tuple : listOf1Tuple",
    HCLEvaluationContext(variables: [
      "listOf2Tuple": .list([.tuple([.true, .zero])]), "listOf1Tuple": .list([.tuple([.true])]),
    ]),
    "Inconsistent conditional result types",
    "The true and false result expressions must have consistent types. Mismatched list element types: The 'true' tuple has length 2, but the 'false' tuple has length 1."
  ),
  ErrorMessageCase(
    "true ? setOf2Tuple : setOf1Tuple",
    HCLEvaluationContext(variables: [
      "setOf2Tuple": .set([.tuple([.true, .zero])]), "setOf1Tuple": .set([.tuple([.true])]),
    ]),
    "Inconsistent conditional result types",
    "The true and false result expressions must have consistent types. Mismatched set element types: The 'true' tuple has length 2, but the 'false' tuple has length 1."
  ),
  ErrorMessageCase(
    "true ? mapOf1Tuple : mapOf2Tuple",
    HCLEvaluationContext(variables: [
      "mapOf1Tuple": .map(["a": .tuple([.true])]),
      "mapOf2Tuple": .map(["a": .tuple([.true, .zero])]),
    ]),
    "Inconsistent conditional result types",
    "The true and false result expressions must have consistent types. Mismatched map element types: The 'true' tuple has length 1, but the 'false' tuple has length 2."
  ),
  ErrorMessageCase(
    "true ? listOfListOf2Tuple : listOfListOf1Tuple",
    HCLEvaluationContext(variables: [
      "listOfListOf2Tuple": .list([.list([.tuple([.true, .zero])])]),
      "listOfListOf1Tuple": .list([.list([.tuple([.true])])]),
    ]),
    "Inconsistent conditional result types",
    // The vague last resort, for cases too complex for the other rules.
    "The true and false result expressions must have consistent types. At least one deeply-nested attribute or element is not compatible across both the 'true' and the 'false' value."
  ),
  // A short circuit of a logical operator still reports type errors on the
  // right side: the left side only guards against problems with values.
  ErrorMessageCase(
    "notobj != null && notobj.foo", HCLEvaluationContext(variables: ["notobj": .true]),
    "Unsupported attribute", "Can't access attributes on a primitive-typed value (bool)."),
  ErrorMessageCase(
    "notobj == null || notobj.foo", HCLEvaluationContext(variables: ["notobj": .true]),
    "Unsupported attribute", "Can't access attributes on a primitive-typed value (bool)."),
  ErrorMessageCase(
    "notlist != null && notlist[0]", HCLEvaluationContext(variables: ["notlist": .true]),
    "Invalid index", "This value does not have any indices."),
  // A short circuit still reports a variable that does not exist, so typos
  // show.
  ErrorMessageCase(
    "value != null && valeu", HCLEvaluationContext(variables: ["value": .true]),
    "Unknown variable", "There is no variable named \"valeu\". Did you mean \"value\"?"),
  // A short circuit still reports type errors on the other side.
  ErrorMessageCase(
    "unknown && \"value\"", HCLEvaluationContext(variables: ["unknown": .unknown(.bool)]),
    "Invalid operand", "Unsuitable value for right operand: a bool is required."),
  ErrorMessageCase(
    "value && \"value\"", HCLEvaluationContext(variables: ["value": .false]),
    "Invalid operand", "Unsuitable value for right operand: a bool is required."),
  ErrorMessageCase(
    "foo(value) && true", HCLEvaluationContext(), "Function calls not allowed",
    "Functions may not be called here."),
  ErrorMessageCase(
    "map != null || map[\"key\"] == \"value\"",
    HCLEvaluationContext(variables: ["map": .null(.map(.string))]),
    "Attempt to index null value", "This value is null, so it does not have any indices."),
]

struct FunctionCallCase: Sendable, CustomTestStringConvertible {
  var name: String
  var expression: HCLSyntax.FunctionCallExpression
  var want: CtyValue
  var diagnosticCount: Int

  init(
    _ name: String, _ expression: HCLSyntax.FunctionCallExpression, _ want: CtyValue,
    _ diagnosticCount: Int
  ) {
    self.name = name
    self.expression = expression
    self.want = want
    self.diagnosticCount = diagnosticCount
  }

  var testDescription: String { name }
}

private func call(_ name: String, _ arguments: CtyValue...) -> HCLSyntax.FunctionCallExpression {
  HCLSyntax.FunctionCallExpression(
    name: name, arguments: arguments.map { HCLSyntax.LiteralValueExpression(value: $0) })
}

private let unknownLength = CtyValue.unknown(.number).refined {
  $0.excludeNull()
  $0.limitNumber(from: .inclusive(.number(0)))
}

private let functionCallCases: [FunctionCallCase] = try! [
  FunctionCallCase(
    "valid call with no conversions", call("length", .string("hello")), .number(5), 0),
  FunctionCallCase(
    "valid call with arg conversion", call("length", .true), .number(4), 0),  // length of "true"
  FunctionCallCase(
    "valid call with unknown arg", call("length", .unknown(.string)), unknownLength, 0),
  FunctionCallCase(
    "valid call with unknown arg needing conversion", call("length", .unknown(.bool)),
    unknownLength, 0),
  FunctionCallCase("valid call with dynamic arg", call("length", .dynamic), unknownLength, 0),
  FunctionCallCase("invalid arg type", call("length", .list([.string("hello")])), .dynamic, 1),
  FunctionCallCase(
    "function with dynamic return type", call("jsondecode", .string("\"hello\"")),
    .string("hello"), 0),
  FunctionCallCase(
    "function with dynamic return type unknown arg", call("jsondecode", .unknown(.string)),
    .dynamic, 0),  // the type depends on the value of the argument
  FunctionCallCase(
    "error in function", call("jsondecode", .string("invalid-json")), .dynamic, 1),  // JSON error
  FunctionCallCase("unknown function", call("lenth"), .dynamic, 1),
]

private let incompleteFunctionCallCases: [(String, HCLPosition)] = [
  ("object({ foo = })", HCLPosition(line: 1, column: 18, byte: 17)),
  ("object({\n  foo =\n})", HCLPosition(line: 3, column: 3, byte: 19)),
  ("object({ foo = }", HCLPosition(line: 0, column: 0, byte: 0)),
  ("object({\n  foo =\n}", HCLPosition(line: 0, column: 0, byte: 0)),
  ("object({\n  foo =\n", HCLPosition(line: 0, column: 0, byte: 0)),
  ("object({\n  foo =\n)", HCLPosition(line: 0, column: 0, byte: 0)),
]

extension HCLSyntaxExpressionTests {
  @Test("TestAllBoolExpressions", arguments: allBoolExpressions)
  func allBool(_ input: String, _ want: CtyValue) {
    let want = want.isKnown ? want : CtyValue.unknown(.bool).refinedAsNotNull()
    let context = HCLEvaluationContext(variables: ["unknown": .unknown(.dynamic)])
    let (expression, parseDiagnostics) = HCLSyntax.parseExpression(
      Array(input.utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
    ).pair
    #expect(!parseDiagnostics.hasErrors, "\(parseDiagnostics)")
    let (got, diagnostics) = expression.evaluate(in: context).pair
    #expect(!diagnostics.hasErrors, "\(diagnostics)")
    // A raw comparison checks the refinements of an unknown result too.
    #expect(got == want, "\(input) resulted in \(got.debugDescription)")
  }

  @Test("TestExpressionErrorMessages", arguments: errorMessageCases)
  func errorMessages(_ test: ErrorMessageCase) {
    let (expression, parseDiagnostics) = HCLSyntax.parseExpression(
      Array(test.input.utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
    ).pair
    let diagnostics = parseDiagnostics + expression.evaluate(in: test.context).diagnostics
    #expect(diagnostics.hasErrors, "unexpected success")
    #expect(
      diagnostics.contains {
        $0.severity == .error && $0.summary == test.summary && $0.detail == test.detail
      }, "missing expected error\n\(diagnostics)")
  }

  @Test("TestFunctionCallExprValue", arguments: functionCallCases)
  func functionCallValue(_ test: FunctionCallCase) {
    let context = HCLEvaluationContext(functions: [
      "length": CtyFunction.stringLength, "jsondecode": CtyFunction.jsonDecode,
    ])
    let (got, diagnostics) = test.expression.evaluate(in: context).pair
    #expect(diagnostics.count == test.diagnosticCount, "\(diagnostics)")
    #expect(got == test.want, "wrong result \(got.debugDescription)")
  }

  @Test(
    "TestParseExpression_incompleteFunctionCall",
    arguments: incompleteFunctionCallCases.enumerated().map { ($0.offset, $0.element) })
  func incompleteFunctionCall(_ index: Int, _ test: (String, HCLPosition)) {
    let (expression, _) = HCLSyntax.parseExpression(
      Array(test.0.utf8), filename: "test.hcl", start: .initial
    ).pair
    #expect(
      expression.range == HCLRange(filename: "test.hcl", start: .initial, end: test.1))
  }
}

@Test("TestExpressionAsTraversal")
func expressionAsTraversal() throws {
  let (expression, _) = HCLSyntax.parseExpression(
    Array("a.b[0][\"c\"]".utf8), filename: "", start: HCLPosition(line: 0, column: 0, byte: 0)
  ).pair
  let (traversal, diagnostics) = result(try expression.requireStaticTraversal())
  #expect(diagnostics.isEmpty, "\(diagnostics)")
  #expect(
    withoutRanges(traversal)
      == HCLTraversal("a", path: [.attribute("b"), .index(.zero), .index("c")]))
}

/// The traversal with each source range removed. The test ignores the
/// ranges.
private func withoutRanges(_ traversal: HCLTraversal?) -> HCLTraversal? {
  traversal.map { traversal in
    HCLTraversal(
      traversal.rootName,
      path: .init(
        traversal.path.map { step -> HCLTraversalStep in
          switch step {
          case .attribute(let name, _): .attribute(name)
          case .index(let key, _): .index(key)
          case .splat: .splat()
          }
        }))
  }
}

private let traversalPatternCases: [(String, HCLTraversal?)] = [
  ("foo", HCLTraversal("foo")),
  ("foo.bar", HCLTraversal("foo", path: [.attribute("bar")])),
  ("foo[0]", HCLTraversal("foo", path: [.index(.zero)])),
  ("foo[\"bar\"]", HCLTraversal("foo", path: [.index(.string("bar"))])),
  ("foo[true]", HCLTraversal("foo", path: [.index(.true)])),
  ("foo[0].bar", HCLTraversal("foo", path: [.index(.zero), .attribute("bar")])),
  ("foo[*]", HCLTraversal("foo", path: [.splat()])),
  ("foo[*].bar", HCLTraversal("foo", path: [.splat(), .attribute("bar")])),
  ("foo[*][0]", HCLTraversal("foo", path: [.splat(), .index(.zero)])),
  ("foo[*].bar[*]", HCLTraversal("foo", path: [.splat(), .attribute("bar"), .splat()])),
  (
    "foo[*].bar[*].baz",
    HCLTraversal("foo", path: [.splat(), .attribute("bar"), .splat(), .attribute("baz")])
  ),
  ("foo[*][*].bar", HCLTraversal("foo", path: [.splat(), .splat(), .attribute("bar")])),
  // An attribute-only splat is not allowed.
  ("foo.*", nil),
  ("foo[*].bar.*.baz", nil),
]

@Test("TestExpressionAsTraversalPattern", arguments: traversalPatternCases)
func expressionAsTraversalPattern(_ source: String, _ want: HCLTraversal?) throws {
  let (expression, parseDiagnostics) = HCLSyntax.parseExpression(
    Array(source.utf8), filename: "", start: .initial
  ).pair
  try #require(!parseDiagnostics.hasErrors, "\(parseDiagnostics)")
  var (got, diagnostics) = result(try expression.requireStaticTraversalPattern())
  if diagnostics.hasErrors {
    got = nil
  }
  #expect(withoutRanges(got) == want)
}

@Test("TestStaticExpressionList")
func staticExpressionList() throws {
  let (expression, _) = HCLSyntax.parseExpression(
    Array("[0, a, true]".utf8), filename: "", start: HCLPosition(line: 0, column: 0, byte: 0)
  ).pair
  let (expressions, diagnostics) = result(try expression.requireStaticElements())
  #expect(diagnostics.isEmpty, "\(diagnostics)")
  let list = try #require(expressions)
  try #require(list.count == 3)
  let first = try #require(list[0] as? HCLSyntax.LiteralValueExpression)
  #expect(first.value == .zero)
}
