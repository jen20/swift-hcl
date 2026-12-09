// HCLDecCommand and the HCLSpecsuite harness run in the test process, on the
// copy in Tests/Vendor/specsuite that Scripts/vendor-specsuite.sh makes.
// Each test file is one case, with the ID `TestSpec/<test name>`, the name
// that the harness of Go HCL prints.

import Testing

@Suite struct SpecsuiteTests {
  static func makeRunner() -> HCLSpecsuite.Runner {
    HCLSpecsuite.Runner(baseDirectory: HCLSpecsuite.testsDirectory)
  }

  static func testNames() -> [String] {
    let runner = makeRunner()
    return runner.testFilenames().map { runner.prettyTestName($0) }
  }

  @Test("TestSpec", arguments: testNames())
  func spec(_ name: String) {
    let runner = Self.makeRunner()
    let filename = HCLSpecsuite.testsDirectory + "/" + name + ".t"
    let diagnostics = runner.runTest(filename)
    if !diagnostics.isEmpty {
      Issue.record(Comment(rawValue: runner.diagnosticText(diagnostics)))
    }
  }

  // The harness finds every test file of the suite, in the
  // order of the reference harness (the files of a directory, then its
  // subdirectories, each sorted by name).
  @Test func findsEveryTestInReferenceOrder() {
    #expect(
      Self.testNames() == [
        "empty",
        "comments/hash_comment",
        "comments/multiline_comment",
        "comments/slash_comment",
        "expressions/heredoc",
        "expressions/operators",
        "expressions/primitive_literals",
        "structure/attributes/expected",
        "structure/attributes/singleline_bad",
        "structure/attributes/unexpected",
        "structure/blocks/single_empty_oneline",
        "structure/blocks/single_expected",
        "structure/blocks/single_oneline",
        "structure/blocks/single_oneline_invalid",
        "structure/blocks/single_unclosed",
      ])
  }
}
