import Testing

// Internal declarations used: HCLJSON.scan, HCLJSON.Token and
// HCLJSON.TokenType. The tests call the internal scanner directly.
@testable import HCL

/// A JSON token in the file "", from its type, bytes and positions.
private func jtok(
  _ type: HCLJSON.TokenType, _ bytes: TestBytes,
  _ startByte: Int, _ startLine: Int, _ startColumn: Int,
  _ endByte: Int, _ endLine: Int, _ endColumn: Int
) -> HCLJSON.Token {
  HCLJSON.Token(
    type: type, bytes: bytes.bytes[...],
    range: rg(startByte, startLine, startColumn, endByte, endLine, endColumn))
}

private struct JSONScanCase: Sendable, CustomTestStringConvertible {
  var id: String
  var input: TestBytes
  var want: [HCLJSON.Token]

  init(_ id: String, _ input: TestBytes, _ want: [HCLJSON.Token]) {
    self.id = id
    self.input = input
    self.want = want
  }

  var testDescription: String { id }
}

private let scanCases: [JSONScanCase] = [
  JSONScanCase(
    "TestScan/#00", "",
    [
      jtok(.endOfFile, "", 0, 1, 1, 0, 1, 1)
    ]),
  JSONScanCase(
    "TestScan/___", "   ",
    [
      jtok(.endOfFile, "", 3, 1, 4, 3, 1, 4)
    ]),
  JSONScanCase(
    "TestScan/{}", "{}",
    [
      jtok(.openBrace, "{", 0, 1, 1, 1, 1, 2),
      jtok(.closeBrace, "}", 1, 1, 2, 2, 1, 3),
      jtok(.endOfFile, "", 2, 1, 3, 2, 1, 3),
    ]),
  JSONScanCase(
    "TestScan/][", "][",
    [
      jtok(.closeBracket, "]", 0, 1, 1, 1, 1, 2),
      jtok(.openBracket, "[", 1, 1, 2, 2, 1, 3),
      jtok(.endOfFile, "", 2, 1, 3, 2, 1, 3),
    ]),
  JSONScanCase(
    "TestScan/:,", ":,",
    [
      jtok(.colon, ":", 0, 1, 1, 1, 1, 2),
      jtok(.comma, ",", 1, 1, 2, 2, 1, 3),
      jtok(.endOfFile, "", 2, 1, 3, 2, 1, 3),
    ]),
  JSONScanCase(
    "TestScan/1", "1",
    [
      jtok(.number, "1", 0, 1, 1, 1, 1, 2),
      jtok(.endOfFile, "", 1, 1, 2, 1, 1, 2),
    ]),
  JSONScanCase(
    "TestScan/__1", "  1",
    [
      jtok(.number, "1", 2, 1, 3, 3, 1, 4),
      jtok(.endOfFile, "", 3, 1, 4, 3, 1, 4),
    ]),
  JSONScanCase(
    "TestScan/__12", "  12",
    [
      jtok(.number, "12", 2, 1, 3, 4, 1, 5),
      jtok(.endOfFile, "", 4, 1, 5, 4, 1, 5),
    ]),
  JSONScanCase(
    "TestScan/1_2", "1 2",
    [
      jtok(.number, "1", 0, 1, 1, 1, 1, 2),
      jtok(.number, "2", 2, 1, 3, 3, 1, 4),
      jtok(.endOfFile, "", 3, 1, 4, 3, 1, 4),
    ]),
  JSONScanCase(
    "TestScan/_1__2", "\n1\n 2",
    [
      jtok(.number, "1", 1, 2, 1, 2, 2, 2),
      jtok(.number, "2", 4, 3, 2, 5, 3, 3),
      jtok(.endOfFile, "", 5, 3, 3, 5, 3, 3),
    ]),
  JSONScanCase(
    "TestScan/-1_2.5", "-1 2.5",
    [
      jtok(.number, "-1", 0, 1, 1, 2, 1, 3),
      jtok(.number, "2.5", 3, 1, 4, 6, 1, 7),
      jtok(.endOfFile, "", 6, 1, 7, 6, 1, 7),
    ]),
  JSONScanCase(
    "TestScan/true", "true",
    [
      jtok(.keyword, "true", 0, 1, 1, 4, 1, 5),
      jtok(.endOfFile, "", 4, 1, 5, 4, 1, 5),
    ]),
  JSONScanCase(
    "TestScan/[true]", "[true]",
    [
      jtok(.openBracket, "[", 0, 1, 1, 1, 1, 2),
      jtok(.keyword, "true", 1, 1, 2, 5, 1, 6),
      jtok(.closeBracket, "]", 5, 1, 6, 6, 1, 7),
      jtok(.endOfFile, "", 6, 1, 7, 6, 1, 7),
    ]),
  JSONScanCase(
    "TestScan/\"\"", "\"\"",
    [
      jtok(.string, "\"\"", 0, 1, 1, 2, 1, 3),
      jtok(.endOfFile, "", 2, 1, 3, 2, 1, 3),
    ]),
  JSONScanCase(
    "TestScan/\"hello\"", "\"hello\"",
    [
      jtok(.string, "\"hello\"", 0, 1, 1, 7, 1, 8),
      jtok(.endOfFile, "", 7, 1, 8, 7, 1, 8),
    ]),
  JSONScanCase(
    "TestScan/\"he\\\"llo\"", "\"he\\\"llo\"",
    [
      jtok(.string, "\"he\\\"llo\"", 0, 1, 1, 9, 1, 10),
      jtok(.endOfFile, "", 9, 1, 10, 9, 1, 10),
    ]),
  JSONScanCase(
    "TestScan/\"hello\\\\\"_1", "\"hello\\\\\" 1",
    [
      jtok(.string, "\"hello\\\\\"", 0, 1, 1, 9, 1, 10),
      jtok(.number, "1", 10, 1, 11, 11, 1, 12),
      jtok(.endOfFile, "", 11, 1, 12, 11, 1, 12),
    ]),
  JSONScanCase(
    "TestScan/\"🇬🇧\"", "\"🇬🇧\"",
    [
      jtok(.string, "\"🇬🇧\"", 0, 1, 1, 10, 1, 4),
      jtok(.endOfFile, "", 10, 1, 4, 10, 1, 4),
    ]),
  JSONScanCase(
    "TestScan/\"á́́́́́́́\"", "\"á́́́́́́́\"",
    [
      jtok(.string, "\"á́́́́́́́\"", 0, 1, 1, 19, 1, 4),
      jtok(.endOfFile, "", 19, 1, 4, 19, 1, 4),
    ]),
  JSONScanCase(
    "TestScan/&", "&",
    [
      jtok(.invalid, "&", 0, 1, 1, 1, 1, 2),
      jtok(.endOfFile, "", 1, 1, 2, 1, 1, 2),
    ]),
]

@Test("TestScan", arguments: scanCases)
private func scan(_ test: JSONScanCase) {
  let got = HCLJSON.scan(test.input.bytes, filename: "", start: .initial)
  #expect(got == test.want)
}

@Test("The scanner counts a tab as two columns and a CR as none")
func scanWhitespaceColumns() {
  let got = HCLJSON.scan(Array("\t\r\n 1".utf8), filename: "", start: .initial)
  #expect(got == [jtok(.number, "1", 4, 2, 2, 5, 2, 3), jtok(.endOfFile, "", 5, 2, 3, 5, 2, 3)])
}
