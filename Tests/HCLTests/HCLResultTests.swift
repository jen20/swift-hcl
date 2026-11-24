// A value together with its diagnostics.

import HCL
import Testing

private let warning = HCLDiagnostic(severity: .warning, summary: "Odd", detail: "")
private let failure = HCLDiagnostic(severity: .error, summary: "Broken", detail: "")

@Suite struct HCLResultTests {
  @Test func getDropsWarnings() throws {
    #expect(try HCLResult(1, diagnostics: [warning]).get() == 1)
  }

  @Test func getThrowsAllDiagnostics() {
    #expect {
      try HCLResult(1, diagnostics: [warning, failure]).get()
    } throws: { error in
      (error as? HCLDiagnostics)?.map(\.summary) == ["Odd", "Broken"]
    }
  }

  @Test(arguments: [1, nil], [[], [warning]])
  func getKeepsAnOptionalValue(value: Int?, diagnostics: HCLDiagnostics) throws {
    let got: Int? = try HCLResult(value, diagnostics: diagnostics).get()
    #expect(got == value)
  }

  @Test(arguments: [1, nil])
  func getThrowsTheErrorsOfAnOptionalValue(value: Int?) {
    let error = #expect(throws: HCLDiagnostics.self) {
      try HCLResult(value, diagnostics: [warning, failure]).get()
    }
    #expect(error?.map(\.summary) == ["Odd", "Broken"])
  }

  @Test func getHasOneMeaningInGenericCode() throws {
    func generic<Value>(_ result: HCLResult<Value>) throws -> Value { try result.get() }
    #expect(try generic(HCLResult<Int?>(nil, diagnostics: [warning])) == nil)
    #expect(try generic(HCLResult<Int?>(1)) == 1)
  }

  @Test(arguments: [[], [warning]])
  func requireValueUnwraps(diagnostics: HCLDiagnostics) throws {
    let value: Int = try HCLResult<Int?>(1, diagnostics: diagnostics).requireValue()
    #expect(value == 1)
  }

  @Test(
    arguments: [
      (nil, [], ["Missing value"]),
      (nil, [warning], ["Odd", "Missing value"]),
      (nil, [warning, failure], ["Odd", "Broken"]),
      (1, [failure], ["Broken"]),
    ] as [(Int?, HCLDiagnostics, [String])])
  func requireValueThrows(value: Int?, diagnostics: HCLDiagnostics, want: [String]) {
    let error = #expect(throws: HCLDiagnostics.self) {
      try HCLResult(value, diagnostics: diagnostics).requireValue()
    }
    #expect(error?.map(\.summary) == want)
    #expect(error?.hasErrors == true)
  }

  @Test func mapKeepsDiagnostics() {
    let result = HCLResult(1, diagnostics: [warning]).map { $0 + 1 }
    #expect(result.value == 2)
    #expect(result.diagnostics.map(\.summary) == ["Odd"])
  }
}
