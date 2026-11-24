import Testing

// Internal declaration used: HCLSyntax.scanStringLit. The test calls it
// directly, and it has no public wrapper.
@testable import HCL

private typealias StringLitCase = (
  id: String, input: String, wantQuoted: [String], wantUnquoted: [String]
)

private let scanStringLitCases: [StringLitCase] = [
  ("TestScanStringLit/#00", "", [], []),
  ("TestScanStringLit/hello", "hello", ["hello"], ["hello"]),
  ("TestScanStringLit/hello_world", "hello world", ["hello world"], ["hello world"]),
  (
    "TestScanStringLit/hello\\nworld", "hello\\nworld", ["hello", "\\n", "world"], ["hello\\nworld"]
  ),
  (
    "TestScanStringLit/hello\\🥁world", "hello\\🥁world", ["hello", "\\🥁", "world"], ["hello\\🥁world"]
  ),
  (
    "TestScanStringLit/hello\\uabcdworld", "hello\\uabcdworld", ["hello", "\\uabcd", "world"],
    ["hello\\uabcdworld"]
  ),
  (
    "TestScanStringLit/hello\\uabcdabcdworld", "hello\\uabcdabcdworld",
    ["hello", "\\uabcd", "abcdworld"], ["hello\\uabcdabcdworld"]
  ),
  (
    "TestScanStringLit/hello\\uabcworld", "hello\\uabcworld", ["hello", "\\uabc", "world"],
    ["hello\\uabcworld"]
  ),
  (
    "TestScanStringLit/hello\\U01234567world", "hello\\U01234567world",
    ["hello", "\\U01234567", "world"], ["hello\\U01234567world"]
  ),
  (
    "TestScanStringLit/hello\\U012345670123world", "hello\\U012345670123world",
    ["hello", "\\U01234567", "0123world"], ["hello\\U012345670123world"]
  ),
  (
    "TestScanStringLit/hello\\Uabcdworld", "hello\\Uabcdworld", ["hello", "\\Uabcd", "world"],
    ["hello\\Uabcdworld"]
  ),
  (
    "TestScanStringLit/hello\\Uabcworld", "hello\\Uabcworld", ["hello", "\\Uabc", "world"],
    ["hello\\Uabcworld"]
  ),
  (
    "TestScanStringLit/hello\\uworld", "hello\\uworld", ["hello", "\\u", "world"], ["hello\\uworld"]
  ),
  (
    "TestScanStringLit/hello\\Uworld", "hello\\Uworld", ["hello", "\\U", "world"], ["hello\\Uworld"]
  ),
  ("TestScanStringLit/hello\\u", "hello\\u", ["hello", "\\u"], ["hello\\u"]),
  ("TestScanStringLit/hello\\U", "hello\\U", ["hello", "\\U"], ["hello\\U"]),
  ("TestScanStringLit/hello\\", "hello\\", ["hello", "\\"], ["hello\\"]),
  (
    "TestScanStringLit/hello$${world}", "hello$${world}", ["hello", "$${", "world}"],
    ["hello", "$${", "world}"]
  ),
  (
    "TestScanStringLit/hello$$world", "hello$$world", ["hello", "$$", "world"],
    ["hello", "$$", "world"]
  ),
  (
    "TestScanStringLit/hello$world", "hello$world", ["hello", "$", "world"],
    ["hello", "$", "world"]
  ),
  ("TestScanStringLit/hello$", "hello$", ["hello", "$"], ["hello", "$"]),
  ("TestScanStringLit/hello$${", "hello$${", ["hello", "$${"], ["hello", "$${"]),
  (
    "TestScanStringLit/hello%%{world}", "hello%%{world}", ["hello", "%%{", "world}"],
    ["hello", "%%{", "world}"]
  ),
  (
    "TestScanStringLit/hello%%world", "hello%%world", ["hello", "%%", "world"],
    ["hello", "%%", "world"]
  ),
  (
    "TestScanStringLit/hello%world", "hello%world", ["hello", "%", "world"],
    ["hello", "%", "world"]
  ),
  ("TestScanStringLit/hello%", "hello%", ["hello", "%"], ["hello", "%"]),
  ("TestScanStringLit/hello%%{", "hello%%{", ["hello", "%%{"], ["hello", "%%{"]),
  (
    "TestScanStringLit/hello\\${world}", "hello\\${world}", ["hello", "\\$", "{world}"],
    ["hello\\", "$", "{world}"]
  ),
  (
    "TestScanStringLit/hello\\%{world}", "hello\\%{world}", ["hello", "\\%", "{world}"],
    ["hello\\", "%", "{world}"]
  ),
  (
    "TestScanStringLit/hello_world#01", "hello\nworld", ["hello", "\n", "world"],
    ["hello", "\n", "world"]
  ),
  (
    "TestScanStringLit/hello_world#02", "hello\rworld", ["hello", "\r", "world"],
    ["hello", "\r", "world"]
  ),
  (
    "TestScanStringLit/hello__world", "hello\r\nworld", ["hello", "\r\n", "world"],
    ["hello", "\r\n", "world"]
  ),
]

private func scan(_ input: String, quoted: Bool) -> [[UInt8]] {
  HCLSyntax.scanStringLit(Array(input.utf8), quoted: quoted).map { Array($0) }
}

@Suite struct HCLSyntaxScanStringLitTests {
  @Test("TestScanStringLit", arguments: scanStringLitCases)
  fileprivate func scanStringLit(_ testCase: StringLitCase) {
    do {
      #expect(scan(testCase.input, quoted: true) == testCase.wantQuoted.map { Array($0.utf8) })
    }
    do {
      #expect(
        scan(testCase.input, quoted: false) == testCase.wantUnquoted.map { Array($0.utf8) })
    }
  }
}
