import Testing

// Internal declaration used: CtyConvert.compareTypes, because the test
// checks the preference order of unification, which has no public
// interface.
@testable import Cty

/// A case of TestCompareTypes.
private struct CompareCase: Sendable, CustomTestStringConvertible {
  let a: CtyType
  let b: CtyType
  let want: Int

  init(_ a: CtyType, _ b: CtyType, _ want: Int) {
    self.a = a
    self.b = b
    self.want = want
  }

  /// The ID of the case.
  var testDescription: String { "\(a.debugDescription),\(b.debugDescription)" }
}

private let compareCases: [CompareCase] = [
  // Primitives
  CompareCase(
    .string,
    .string,
    0
  ),
  CompareCase(
    .string,
    .number,
    -1
  ),
  CompareCase(
    .number,
    .string,
    1
  ),
  CompareCase(
    .string,
    .bool,
    -1
  ),
  CompareCase(
    .bool,
    .string,
    1
  ),
  CompareCase(
    .bool,
    .number,
    0
  ),
  CompareCase(
    .number,
    .bool,
    0
  ),

  // Lists
  CompareCase(
    .list(.string),
    .list(.string),
    0
  ),
  CompareCase(
    .list(.string),
    .list(.number),
    -1
  ),
  CompareCase(
    .list(.number),
    .list(.string),
    1
  ),
  CompareCase(
    .list(.string),
    .string,
    0
  ),

  // Sets
  CompareCase(
    .set(.string),
    .set(.string),
    0
  ),
  CompareCase(
    .set(.string),
    .set(.number),
    -1
  ),
  CompareCase(
    .set(.number),
    .set(.string),
    1
  ),
  CompareCase(
    .set(.string),
    .string,
    0
  ),

  // Maps
  CompareCase(
    .map(.string),
    .map(.string),
    0
  ),
  CompareCase(
    .map(.string),
    .map(.number),
    -1
  ),
  CompareCase(
    .map(.number),
    .map(.string),
    1
  ),
  CompareCase(
    .map(.string),
    .string,
    0
  ),

  // Objects
  CompareCase(
    .emptyObject,
    .emptyObject,
    0
  ),
  CompareCase(
    .emptyObject,
    .object([
      "name": .string
    ]),
    0
  ),
  CompareCase(
    .object([
      "name": .string
    ]),
    .object([
      "name": .string
    ]),
    0
  ),
  CompareCase(
    .object([
      "name": .string,
      "number": .number,
    ]),
    .object([
      "name": .string
    ]),
    0
  ),
  CompareCase(
    .object([
      "number": .number
    ]),
    .object([
      "name": .string
    ]),
    0
  ),
  CompareCase(
    .object([
      "name": .string,
      "number": .number,
    ]),
    .object([
      "name": .string,
      "number": .number,
    ]),
    0
  ),
  CompareCase(
    .object([
      "name": .string,
      "number": .string,
    ]),
    .object([
      "name": .string,
      "number": .number,
    ]),
    -1
  ),
  CompareCase(
    .object([
      "name": .string,
      "number": .number,
    ]),
    .object([
      "name": .string,
      "number": .string,
    ]),
    1
  ),
  CompareCase(
    // This is the tricky case where comparing types doesn't tell
    // the whole story, because there is a third type C where both
    // attributes are strings which would be a common base type
    // of these.
    .object([
      "a": .string,
      "b": .number,
    ]),
    .object([
      "a": .number,
      "b": .string,
    ]),
    0
  ),

  // Tuples
  CompareCase(
    .emptyTuple,
    .emptyTuple,
    0
  ),
  CompareCase(
    .emptyTuple,
    .tuple([.string]),
    0
  ),
  CompareCase(
    .tuple([.string]),
    .tuple([.string]),
    0
  ),
  CompareCase(
    .tuple([.string, .number]),
    .tuple([.string]),
    0
  ),
  CompareCase(
    .tuple([.string, .number]),
    .tuple([.string, .number]),
    0
  ),
  CompareCase(
    .tuple([.string, .string]),
    .tuple([.string, .number]),
    -1
  ),
  CompareCase(
    .tuple([.string, .number]),
    .tuple([.string, .string]),
    1
  ),
  CompareCase(
    // This is the tricky case where comparing types doesn't tell
    // the whole story, because there is a third type C where both
    // elements are strings which would be a common base type
    // of these.
    .tuple([.string, .number]),
    .tuple([.number, .string]),
    0
  ),

  // Lists and Sets
  CompareCase(
    .set(.string),
    .list(.string),
    1
  ),
  CompareCase(
    .list(.string),
    .set(.string),
    -1
  ),
  CompareCase(
    .list(.string),
    .set(.number),
    -1
  ),
  CompareCase(
    .set(.number),
    .list(.string),
    1
  ),
  CompareCase(
    .list(.number),
    .set(.string),
    -1
  ),
  CompareCase(
    .set(.string),
    .list(.number),
    1
  ),

  // Dynamics
  CompareCase(
    .dynamic,
    .dynamic,
    0
  ),
  CompareCase(
    .dynamic,
    .string,
    1
  ),
  CompareCase(
    .string,
    .dynamic,
    -1
  ),
  CompareCase(
    .number,
    .dynamic,
    -1
  ),
  CompareCase(
    .dynamic,
    .number,
    1
  ),
  CompareCase(
    .bool,
    .dynamic,
    -1
  ),
  CompareCase(
    .dynamic,
    .bool,
    1
  ),
]

@Suite struct CtyConvertCompareTypesTests {
  @Test("TestCompareTypes", arguments: compareCases)
  fileprivate func compareTypes(_ test: CompareCase) {
    let got = CtyConvert.compareTypes(test.a, test.b).run()
    #expect(got == test.want)
  }
}
