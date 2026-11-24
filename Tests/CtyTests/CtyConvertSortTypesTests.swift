import Testing

// Internal declaration used: CtyConvert.sortTypes, because the test
// checks the preference order of unification, which has no public
// interface.
@testable import Cty

/// A case of TestSortTypes.
private struct SortCase: Sendable, CustomTestStringConvertible {
  let input: [CtyType]
  let want: [CtyType]

  init(_ input: [CtyType], _ want: [CtyType]) {
    self.input = input
    self.want = want
  }

  /// The ID of the case: the list of the input types.
  var testDescription: String {
    "[]cty.Type{" + input.map(\.debugDescription).joined(separator: ", ") + "}"
  }
}

private let sortCases: [SortCase] = [
  SortCase(
    [],
    []
  ),
  SortCase(
    [.string, .number],
    [.string, .number]
  ),
  SortCase(
    [.number, .string],
    [.string, .number]
  ),
  SortCase(
    [.string, .bool],
    [.string, .bool]
  ),
  SortCase(
    [.bool, .string],
    [.string, .bool]
  ),
  SortCase(
    [.bool, .string, .number],
    [.string, .bool, .number]
  ),
  SortCase(
    [.number, .string, .bool],
    [.string, .number, .bool]
  ),
  SortCase(
    [.string, .string],
    [.string, .string]
  ),
  SortCase(
    [.number, .string, .number],
    [.string, .number, .number]
  ),
  SortCase(
    [.string, .list(.string)],
    [.string, .list(.string)]
  ),
  SortCase(
    [.list(.string), .string],
    [.list(.string), .string]
  ),
  SortCase(
    // This result is somewhat arbitrary, but the important thing
    // is that it is consistent.
    [.bool, .list(.string), .string],
    [.list(.string), .string, .bool]
  ),
  SortCase(
    [.string, .dynamic],
    [.string, .dynamic]
  ),
  SortCase(
    [.dynamic, .string],
    [.string, .dynamic]
  ),
]

@Suite struct CtyConvertSortTypesTests {
  @Test("TestSortTypes", arguments: sortCases)
  fileprivate func sortTypes(_ test: SortCase) {
    let indices = CtyConvert.sortTypes(test.input).run()
    #expect(indices.count == test.input.count)
    #expect(indices.map { test.input[$0] } == test.want)
  }
}
