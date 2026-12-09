// SpecsuiteTests runs each test as a
// case of a Swift test and records its problems as an issue.

import HCL

/// A harness that runs the HCL specsuite with hcldec, as the hclspecsuite
/// program of Go HCL does. Only SpecsuiteTests uses it.
enum HCLSpecsuite {
  /// The vendored `specsuite/tests` directory, found from the path of this
  /// file.
  static let testsDirectory: String = {
    var path = #filePath.split(omittingEmptySubsequences: false) { $0 == "/" || $0 == "\\" }
    // Drop HCLExtensionsTests/HCLSpecsuite/HCLSpecsuite.swift to get to Tests.
    path.removeLast(3)
    return (path + ["Vendor", "specsuite", "tests"]).joined(separator: "/")
  }()

  typealias LogBeginCallback = (_ testName: String, _ testFile: TestFile?) -> Void

  typealias LogProblemsCallback = (
    _ testName: String, _ testFile: TestFile?, _ diagnostics: HCLDiagnostics
  ) -> Void
}

extension HCLSpecsuite.Runner {
  /// The diagnostics as text, with the source of the files that the
  /// harness has read, as hclspecsuite writes them (without color).
  func diagnosticText(_ diagnostics: HCLDiagnostics) -> String {
    let writer = HCLDiagnosticTextWriter(files: parser.files, width: 80)
    return writer.text(for: diagnostics)
  }
}
