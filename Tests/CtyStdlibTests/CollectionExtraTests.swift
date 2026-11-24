// Tests of the collection functions. go-cty v1.19.0 gives the same
// results, except for the depth test and a setproduct whose size overflows
// to zero.

import Cty
import CtyStdlib
import TestSupport
import Testing

@Test func compact() throws {
  #expect(
    try CtyFunction.compact(.list([.string("a"), .string(""), .null(.string), .string("b")]))
      == .list([.string("a"), .string("b")]))
  #expect(try CtyFunction.compact(.list([.string("")])) == .emptyList(of: .string))
  #expect(
    try CtyFunction.compact(.list([.unknown(.string)]))
      == CtyValue.unknown(.list(.string)).refinedAsNotNull())
}

@Test func chunklistOfAnEmptyListWithSizeZero() throws {
  // An empty list has no chunks, even with a size of zero.
  #expect(
    try CtyFunction.chunkList(CtyValue.emptyList(of: .string).marked("a"), .zero)
      == CtyValue.emptyList(of: .list(.string)).marked("a"))
}

@Test func mergeOfANumberFails() {
  #expect {
    try CtyFunction.merge(.number(1))
  } throws: {
    "\($0)" == #"arguments must be maps or objects, got "number""#
  }
}

@Test func zipmapWithANullKeyFails() {
  #expect {
    try CtyFunction.zipMap(.list([.null(.string)]), .list([.true]))
  } throws: {
    errorText($0) == "key at index 0 is null"
  }
}

@Test(arguments: [62, 63])
func setproductTooLargeFails(argumentCount: Int) throws {
  // The product of 62 or 63 lists of two elements is too large to
  // allocate, or overflows Int.
  let two = try CtyValue.list([.string("a"), .string("b")])
  #expect {
    try CtyFunction.setProduct.call(Array(repeating: two, count: argumentCount))
  } throws: {
    "\($0)" == "the product has too many elements"
  }
}

@Test func setproductThatOverflowsToZeroFails() throws {
  // go-cty wraps the product of the lengths of 64 lists of two elements
  // to 0, and gives an empty list. setproduct throws, as for any overflow.
  let two = try CtyValue.list([.string("a"), .string("b")])
  #expect {
    try CtyFunction.setProduct.call(Array(repeating: two, count: 64))
  } throws: {
    "\($0)" == "the product has too many elements"
  }
}

@Test func flattenOfDeeplyNestedTuples() throws {
  // flatten uses a stack on the heap, so the depth of the input does not
  // overflow the system stack.
  var value = CtyValue.tuple([.string("x")])
  for _ in 0..<100_000 {
    value = .tuple([value, .number(1)])
  }
  let result = try CtyFunction.flatten(value)
  #expect(result.elementCount == 100_001)
  #expect(result.element(at: .number(0)) == .string("x"))
}

@Test func mergeDropsTheMarksOfANullArgument() throws {
  // go-cty skips a null argument before it reads the marks.
  #expect(
    try CtyFunction.merge(CtyValue.null(.map(.string)).marked("a"), .map(["k": .string("v")]))
      == CtyValue.map(["k": .string("v")]))
}

/// A call that returns an unknown value before the implementation runs
/// drops the marks of an argument that handles its own marks, as in
/// go-cty. go-cty v1.19.0 gives these results.
@Test(
  "An early unknown result has no marks of the arguments that allow marks",
  arguments: [
    ("element", CtyFunction.element, [unknownList, .number(0)], CtyValue.unknown(.string)),
    (
      "element with an unknown index", CtyFunction.element,
      [knownList.marked("s"), .unknown(.number)], .unknown(.string)
    ),
    (
      "element of a dynamic value", CtyFunction.element, [.dynamic.marked("s"), .number(0)],
      .dynamic
    ),
    (
      "chunklist", CtyFunction.chunkList, [unknownList, .number(1)],
      unknownNotNull(.list(.list(.string)))
    ),
    (
      "chunklist with an unknown size", CtyFunction.chunkList,
      [knownList, CtyValue.unknown(.number).marked("s")], unknownNotNull(.list(.list(.string)))
    ),
    (
      "flatten", CtyFunction.flatten, [CtyValue.unknown(.list(.list(.string))).marked("s")],
      .dynamic
    ),
    ("lookup", CtyFunction.lookup, [unknownMap, .string("a"), .string("x")], .unknown(.string)),
    (
      "lookup with an unknown key", CtyFunction.lookup,
      [knownMap, CtyValue.unknown(.string).marked("s"), .string("x")], .unknown(.string)
    ),
    ("merge", CtyFunction.merge, [unknownMap, knownMap], unknownNotNull(.map(.string))),
    ("reverselist", CtyFunction.reverseList, [unknownList], unknownNotNull(.list(.string))),
    (
      "slice", CtyFunction.slice, [unknownList, .number(0), .number(1)],
      unknownNotNull(.list(.string))
    ),
    ("values", CtyFunction.values, [unknownMap], unknownNotNull(.list(.string))),
    ("zipmap", CtyFunction.zipMap, [unknownList, knownList], unknownNotNull(.map(.string))),
    (
      "zipmap with unknown values", CtyFunction.zipMap, [knownList, unknownList],
      unknownNotNull(.map(.string))
    ),
    ("keys of a dynamic value", CtyFunction.keys, [.dynamic.marked("s")], .dynamic),
    (
      "setproduct of a dynamic value", CtyFunction.setProduct, [.dynamic.marked("s"), knownList],
      .dynamic
    ),
  ] as [(String, CtyFunction, [CtyValue], CtyValue)])
func earlyUnknownResultHasNoMarks(
  _ name: String, _ function: CtyFunction, _ arguments: [CtyValue], _ want: CtyValue
) throws {
  let got = try function.call(arguments)
  #expect(got == want, "\(name)")
  #expect(!got.containsMarks, "\(name)")
}

@Test func elementOfAMarkedListKeepsTheMark() throws {
  #expect(try CtyFunction.element(knownList.marked("s"), .number(0)) == .string("a").marked("s"))
}

private let unknownList = CtyValue.unknown(.list(.string)).marked("s")
private let unknownMap = CtyValue.unknown(.map(.string)).marked("s")
private let knownList = try! CtyValue.list([.string("a")])
private let knownMap = try! CtyValue.map(["a": .string("b")])

private func unknownNotNull(_ type: CtyType) -> CtyValue {
  CtyValue.unknown(type).refinedAsNotNull()
}
