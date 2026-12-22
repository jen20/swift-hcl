import Testing

// Internal declaration used: CtySet.Set.buckets, because the test
// checks the buckets that each operation leaves.
@testable import Cty

@Suite struct CtySetOpsInternalTests {
  // TestBasicSetOps tests the fundamental operations, whose
  // implementations operate directly on the underlying data structure.
  @Test("TestBasicSetOps")
  func basicSetOps() {
    var s = CtySet.Set(rules: TestRules())
    var want: [UInt32: [Int]] = [:]
    #expect(s.buckets == want)
    s.insert(1)
    want[1] = [1]
    #expect(s.buckets == want)
    #expect(s.contains(1))
    s.insert(2)
    want[2] = [2]
    #expect(s.buckets == want)
    #expect(s.contains(2))

    // TestRules give 17 and 33 the same hash as 1, so the bucket of 1
    // gets more than one value.
    #expect(!s.contains(17))
    s.insert(17)
    s.insert(33)
    want[1]! += [17, 33]
    #expect(s.buckets == want)
    #expect(s.contains(17))
    #expect(s.contains(33))

    var values: [Int] = []
    for value in s { values.append(value) }
    #expect(values.sorted() == [1, 2, 17, 33])

    s.remove(2)
    want[2] = nil
    #expect(s.buckets == want)

    s.remove(17)
    want[1] = [1, 33]
    #expect(s.buckets == want)

    s.remove(1)
    want[1] = [33]
    #expect(s.buckets == want)

    s.remove(33)
    want[1] = nil
    #expect(s.buckets == want)

    values = []
    for value in s { values.append(value) }
    #expect(values.isEmpty)
  }
}
