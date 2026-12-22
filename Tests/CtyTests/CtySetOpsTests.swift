import Testing

@testable import Cty

/// Rules for tests that accept only ints, with a hash of the int modulo 16,
/// so that two values that are not equivalent can have the same hash.
struct TestRules: CtySet.Rules {
  func hash(_ value: Int) -> UInt32 {
    UInt32(value % 16)
  }

  func equivalent(_ a: Int, _ b: Int) -> Bool {
    a == b
  }

  func sameRules(_ other: any CtySet.Rules<Int>) -> Bool {
    // All TestRules values are equal, so a type check is enough.
    other is TestRules
  }
}

@Suite struct CtySetOpsTests {
  static func set(_ values: [Int]) -> CtySet.Set<Int> {
    CtySet.Set(rules: TestRules(), values: values)
  }

  static func sortedValues(_ set: CtySet.Set<Int>) -> [Int] {
    set.values.sorted()
  }

  static let unionCases: [([Int], [Int], [Int])] = [
    ([], [], []),
    ([1], [], [1]),
    ([1], [2], [1, 2]),
    ([1], [1], [1]),
    ([17, 33], [1], [1, 17, 33]),
    ([17, 33], [2, 1], [1, 2, 17, 33]),
  ]

  @Test("TestUnion", arguments: unionCases.enumerated().map { $0 })
  func union(index: Int, test: (s1: [Int], s2: [Int], want: [Int])) {
    let got = Self.set(test.s1).union(Self.set(test.s2))
    #expect(Self.sortedValues(got) == test.want)
  }

  static let intersectionCases: [([Int], [Int], [Int])] = [
    ([], [], []),
    ([1], [], []),
    ([1], [2], []),
    ([1], [1], [1]),
    ([1, 17], [1, 2, 3], [1]),
    ([3, 2, 1], [1, 2, 3], [1, 2, 3]),
    ([17, 33], [1], []),
    ([17, 33], [2, 1], []),
  ]

  @Test("TestIntersection", arguments: intersectionCases.enumerated().map { $0 })
  func intersection(index: Int, test: (s1: [Int], s2: [Int], want: [Int])) {
    let got = Self.set(test.s1).intersection(Self.set(test.s2))
    #expect(Self.sortedValues(got) == test.want)
  }

  static let subtractCases: [([Int], [Int], [Int])] = [
    ([], [], []),
    ([1], [], [1]),
    ([1], [2], [1]),
    ([1], [1], []),
    ([1, 17], [1, 2, 3], [17]),
    ([3, 2, 1], [1, 2, 3], []),
    ([17, 33], [1], [17, 33]),
    ([17, 33], [2, 1], [17, 33]),
  ]

  @Test("TestSubtract", arguments: subtractCases.enumerated().map { $0 })
  func subtract(index: Int, test: (s1: [Int], s2: [Int], want: [Int])) {
    let got = Self.set(test.s1).subtracting(Self.set(test.s2))
    #expect(Self.sortedValues(got) == test.want)
  }

  static let symmetricDifferenceCases: [([Int], [Int], [Int])] = [
    ([], [], []),
    ([1], [], [1]),
    ([1], [2], [1, 2]),
    ([1], [1], []),
    ([1, 17], [1, 2, 3], [2, 3, 17]),
    ([3, 2, 1], [1, 2, 3], []),
    ([17, 33], [1], [1, 17, 33]),
    ([17, 33], [2, 1], [1, 2, 17, 33]),
  ]

  @Test("TestSymmetricDifference", arguments: symmetricDifferenceCases.enumerated().map { $0 })
  func symmetricDifference(index: Int, test: (s1: [Int], s2: [Int], want: [Int])) {
    let got = Self.set(test.s1).symmetricDifference(Self.set(test.s2))
    #expect(Self.sortedValues(got) == test.want)
  }

  // TestRules give 1, 17 and 33 the same hash.
  @Test func countFollowsEachChange() {
    var s = Self.set([])
    #expect(s.isEmpty)
    for value in [1, 17, 33, 2, 17, 1] { s.insert(value) }
    #expect(s.count == 4)
    s.remove(49)
    s.remove(3)
    #expect(s.count == 4)

    var copy = s
    copy.remove(17)
    copy.remove(17)
    #expect(copy.count == 3)
    #expect(s.count == 4)
    for value in [1, 33, 2] { copy.remove(value) }
    #expect(copy.count == 0)
    #expect(copy.isEmpty)
    #expect(!s.isEmpty)
  }

  @Test func algebraKeepsTheCountAndTheOrder() {
    let a = Self.set([33, 2, 1, 17])
    let b = Self.set([49, 17, 3, 1])
    for (got, want) in [
      (a.union(b), [33, 1, 17, 49, 2, 3]),
      (a.intersection(b), [1, 17]),
      (a.subtracting(b), [33, 2]),
      (a.symmetricDifference(b), [33, 49, 2, 3]),
      (a.subtracting(a), []),
    ] {
      #expect(got.values == want)
      #expect(got.count == want.count)
      #expect(got.isEmpty == want.isEmpty)
    }
  }

  // Sets are values, so a change to a copy does not change
  // the original.
  @Test func setsAreValues() {
    let original = Self.set([1, 2])
    var copy = original
    copy.insert(3)
    copy.remove(1)
    #expect(Self.sortedValues(original) == [1, 2])
    #expect(Self.sortedValues(copy) == [2, 3])
    #expect(original.hasRules(TestRules()))
    #expect(original.count == 2)
    #expect(Array(original).sorted() == [1, 2])
  }
}
