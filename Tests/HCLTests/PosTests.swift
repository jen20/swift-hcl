import Testing

@testable import HCL

/// A range in the file with no name, from its start and end positions as
/// byte, line and column.
private func r(
  _ startByte: Int, _ startLine: Int, _ startColumn: Int,
  _ endByte: Int, _ endLine: Int, _ endColumn: Int
) -> HCLRange {
  HCLRange(
    filename: "",
    start: HCLPosition(line: startLine, column: startColumn, byte: startByte),
    end: HCLPosition(line: endLine, column: endColumn, byte: endByte)
  )
}

@Suite struct PosTests {
  @Test(
    "TestRangeOver",
    arguments: [
      (r(2, 1, 3, 4, 1, 5), r(1, 1, 2, 5, 1, 6), r(1, 1, 2, 5, 1, 6)),
      (r(0, 1, 1, 4, 1, 5), r(1, 1, 2, 5, 1, 6), r(0, 1, 1, 5, 1, 6)),
      (r(2, 1, 3, 6, 1, 7), r(1, 1, 2, 5, 1, 6), r(1, 1, 2, 6, 1, 7)),
      (r(1, 1, 2, 5, 1, 6), r(2, 1, 3, 4, 1, 5), r(1, 1, 2, 5, 1, 6)),
      (r(1, 1, 2, 4, 1, 5), r(1, 1, 2, 5, 1, 6), r(1, 1, 2, 5, 1, 6)),
      (r(2, 1, 3, 5, 1, 6), r(1, 1, 2, 5, 1, 6), r(1, 1, 2, 5, 1, 6)),
      (r(2, 1, 3, 5, 1, 6), r(2, 1, 3, 5, 1, 6), r(2, 1, 3, 5, 1, 6)),
      (r(0, 1, 1, 2, 1, 3), r(4, 1, 5, 6, 1, 7), r(0, 1, 1, 6, 1, 7)),
      (r(4, 1, 5, 6, 1, 7), r(0, 1, 1, 2, 1, 3), r(0, 1, 1, 6, 1, 7)),
    ])
  func rangeOver(a: HCLRange, b: HCLRange, want: HCLRange) {
    #expect(a.union(b) == want)
  }

  @Test(
    "TestPosOverlap",
    arguments: [
      (r(2, 1, 3, 4, 1, 5), r(1, 1, 2, 5, 1, 6), r(2, 1, 3, 4, 1, 5)),
      (r(0, 1, 1, 4, 1, 5), r(1, 1, 2, 5, 1, 6), r(1, 1, 2, 4, 1, 5)),
      (r(2, 1, 3, 6, 1, 7), r(1, 1, 2, 5, 1, 6), r(2, 1, 3, 5, 1, 6)),
      (r(1, 1, 2, 5, 1, 6), r(2, 1, 3, 4, 1, 5), r(2, 1, 3, 4, 1, 5)),
      (r(1, 1, 2, 4, 1, 5), r(1, 1, 2, 5, 1, 6), r(1, 1, 2, 4, 1, 5)),
      (r(2, 1, 3, 5, 1, 6), r(1, 1, 2, 5, 1, 6), r(2, 1, 3, 5, 1, 6)),
      (r(2, 1, 3, 5, 1, 6), r(2, 1, 3, 5, 1, 6), r(2, 1, 3, 5, 1, 6)),
      (r(0, 1, 1, 2, 1, 3), r(4, 1, 5, 6, 1, 7), nil),
      (r(4, 1, 5, 6, 1, 7), r(0, 1, 1, 2, 1, 3), nil),
    ] as [(HCLRange, HCLRange, HCLRange?)])
  func posOverlap(a: HCLRange, b: HCLRange, want: HCLRange?) {
    #expect(a.intersection(b) == want)
  }

  @Test(
    "TestRangePartitionAround",
    arguments: [
      (
        r(2, 1, 3, 4, 1, 5), r(1, 1, 2, 5, 1, 6), r(2, 1, 3, 2, 1, 3), r(2, 1, 3, 4, 1, 5),
        r(4, 1, 5, 4, 1, 5)
      ),
      (
        r(0, 1, 1, 4, 1, 5), r(1, 1, 2, 5, 1, 6), r(0, 1, 1, 1, 1, 2), r(1, 1, 2, 4, 1, 5),
        r(4, 1, 5, 4, 1, 5)
      ),
      (
        r(2, 1, 3, 5, 1, 6), r(1, 1, 2, 5, 1, 6), r(2, 1, 3, 2, 1, 3), r(2, 1, 3, 5, 1, 6),
        r(5, 1, 6, 5, 1, 6)
      ),
      (
        r(1, 1, 2, 5, 1, 6), r(2, 1, 3, 4, 1, 5), r(1, 1, 2, 2, 1, 3), r(2, 1, 3, 4, 1, 5),
        r(4, 1, 5, 5, 1, 6)
      ),
    ])
  func rangePartitionAround(
    outer: HCLRange, inner: HCLRange,
    wantBefore: HCLRange, wantOverlap: HCLRange, wantAfter: HCLRange
  ) {
    let (before, overlap, after) = outer.partition(around: inner)
    #expect(before == wantBefore)
    #expect(overlap == wantOverlap)
    #expect(after == wantAfter)
  }

  @Test func slicesSourceBytes() {
    let source = Array("hello".utf8)
    #expect(source[r(1, 1, 2, 3, 1, 4)].map { Array($0) } == Array("el".utf8))
    #expect(source[r(1, 1, 2, 9, 1, 10)] == nil)
    #expect(source[r(3, 1, 4, 1, 1, 2)] == nil)
  }

  @Test func unknownRanges() {
    #expect(HCLRange.unknown.isUnknown)
    #expect(HCLRange.unknown.description == "unknown location")
    #expect(HCLRange(filename: "a.hcl").description == "a.hcl")
    #expect(!r(0, 1, 1, 0, 1, 1).isUnknown)
  }
}
