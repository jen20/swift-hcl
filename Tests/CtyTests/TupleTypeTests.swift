import Cty
import Testing

@Suite struct TupleTypeTests {
  static let equalsCases: [(CtyType, CtyType, Bool)] = [
    (.tuple([]), .tuple([]), true),
    (.emptyTuple, .tuple([]), true),
    (.tuple([.string]), .tuple([.string]), true),
    (.tuple([.tuple([.string])]), .tuple([.tuple([.string])]), true),
    (.tuple([.string]), .emptyTuple, false),
    (.tuple([.string]), .tuple([.number]), false),
    (.tuple([.string]), .tuple([.string, .number]), false),
    (.tuple([.string]), .tuple([.tuple([.string])]), false),
  ]

  @Test("TestTupleTypeEquals", arguments: equalsCases)
  func tupleTypeEquals(lhs: CtyType, rhs: CtyType, expected: Bool) {
    #expect((lhs == rhs) == expected)
  }
}
