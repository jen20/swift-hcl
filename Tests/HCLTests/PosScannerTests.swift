import HCL
import Testing

private func r(
  _ startByte: Int, _ startLine: Int, _ startColumn: Int,
  _ endByte: Int, _ endLine: Int, _ endColumn: Int
) -> HCLRange {
  HCLRange(
    start: HCLPosition(line: startLine, column: startColumn, byte: startByte),
    end: HCLPosition(line: endLine, column: endColumn, byte: endByte)
  )
}

private let posScannerCases:
  [(name: String, input: String, want: [HCLRange], wantTokens: [String])] = [
    ("empty", "", [], []),
    ("single line", "hello", [r(0, 1, 1, 5, 1, 6)], ["hello"]),
    ("single line with trailing UNIX newline", "hello\n", [r(0, 1, 1, 5, 1, 6)], ["hello"]),
    ("single line with trailing Windows newline", "hello\r\n", [r(0, 1, 1, 5, 1, 6)], ["hello"]),
    (
      "two lines with UNIX newline", "hello\nworld",
      [r(0, 1, 1, 5, 1, 6), r(6, 2, 1, 11, 2, 6)], ["hello", "world"]
    ),
    (
      "two lines with Windows newline", "hello\r\nworld",
      [r(0, 1, 1, 5, 1, 6), r(7, 2, 1, 12, 2, 6)], ["hello", "world"]
    ),
    (
      "blank line with UNIX newlines", "hello\n\nworld",
      [r(0, 1, 1, 5, 1, 6), r(6, 2, 1, 6, 2, 1), r(7, 3, 1, 12, 3, 6)], ["hello", "", "world"]
    ),
    (
      "blank line with Windows newlines", "hello\r\n\r\nworld",
      [r(0, 1, 1, 5, 1, 6), r(7, 2, 1, 7, 2, 1), r(9, 3, 1, 14, 3, 6)], ["hello", "", "world"]
    ),
    (
      "two lines with combiner and UNIX newline", "foo \u{1f469}\u{1f3ff} bar\nbaz",
      [r(0, 1, 1, 16, 1, 10), r(17, 2, 1, 20, 2, 4)], ["foo \u{1f469}\u{1f3ff} bar", "baz"]
    ),
    (
      "two lines with combiner and Windows newline", "foo \u{1f469}\u{1f3ff} bar\r\nbaz",
      [r(0, 1, 1, 16, 1, 10), r(18, 2, 1, 21, 2, 4)], ["foo \u{1f469}\u{1f3ff} bar", "baz"]
    ),
  ]

@Suite struct PosScannerTests {
  @Test("TestPosScanner", arguments: posScannerCases)
  func posScanner(
    _ testCase: (name: String, input: String, want: [HCLRange], wantTokens: [String])
  ) {
    let tokens = Array(HCLRangeScanner(Array(testCase.input.utf8), filename: ""))
    #expect(tokens.map(\.range) == testCase.want)
    #expect(tokens.map { String(decoding: $0.bytes, as: UTF8.self) } == testCase.wantTokens)
  }

  // A split function that gives nil stops the scan at the position where it
  // did.
  @Test func splitStops() {
    var scanner = HCLRangeScanner(Array("ab".utf8), filename: "f") {
      $0.first == UInt8(ascii: "a") ? (length: 1, advance: 1) : nil
    }
    #expect(scanner.next()?.range.end.byte == 1)
    #expect(scanner.next() == nil)
    #expect(scanner.position == HCLPosition(line: 1, column: 2, byte: 1))
  }

  // A scan of part of a file counts from the given line and column, and
  // a byte that is not UTF-8 counts as one column. The byte offset of the
  // start position is also the offset in the bytes.
  @Test func startPositionAndInvalidUTF8() {
    let start = HCLPosition(line: 3, column: 5, byte: 0)
    var scanner = HCLRangeScanner([0x61, 0xFF, 0x62], filename: "", start: start)
    #expect(scanner.next()?.range == r(0, 3, 5, 3, 3, 8))
  }
}
