import HCL

extension HCLSpecsuite {
  static func severityString(_ severity: HCLDiagnosticSeverity) -> String {
    switch severity {
    case .error: "error"
    case .warning: "warning"
    }
  }

  static func rangeString(_ range: HCLRange) -> String {
    "from line \(range.start.line) column \(range.start.column) byte \(range.start.byte)"
      + " to line \(range.end.line) column \(range.end.column) byte \(range.end.byte)"
  }
}
