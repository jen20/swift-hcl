import Cty
import HCL
import Testing

/// A function of no parameters whose implementation always fails.
private let failing = CtyFunction(
  returning: .string,
  implementation: { _, _ in throw CtyError("the expected error") })

/// An extra value that wraps another one.
private struct DiagnosticExtraWrapper: HCLDiagnosticExtra {
  var wrappedExtra: (any HCLDiagnosticExtra)?
}

private func diagnostics(_ input: String, _ context: HCLEvaluationContext) -> HCLDiagnostics {
  let (expression, parseDiagnostics) = HCLSyntax.parseExpression(
    Array(input.utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
  ).pair
  let diagnostics = parseDiagnostics + expression.evaluate(in: context).diagnostics
  #expect(diagnostics.hasErrors, "unexpected success")
  return diagnostics
}

@Suite struct HCLSyntaxExpressionTypeparamsTests {
  // The errors of calls of unknown functions.
  @Test(
    "TestExpressionDiagnosticExtra",
    arguments: [("boop()", nil), ("ns::source::boop()", "ns::source::")])
  func unknownFunction(_ input: String, _ namespace: String?) {
    let found = diagnostics(input, HCLEvaluationContext(functions: ["zap": failing])).lazy
      .compactMap { $0.extra(as: HCLSyntax.UnknownFunction.self) }
      .first
    #expect(found?.name == "boop")
    #expect(found?.namespace == namespace)
  }

  // The error of the function itself.
  @Test("TestExpressionDiagnosticExtra", arguments: ["unwrapped", "wrapped"])
  func functionCallError(_ subtest: String) {
    var found = diagnostics("boop()", HCLEvaluationContext(functions: ["boop": failing]))
    if subtest == "wrapped" {
      // The extra values can be inside wrappers too.
      found = HCLDiagnostics(
        found.map { diagnostic in
          HCLDiagnostic(
            severity: diagnostic.severity, summary: diagnostic.summary, detail: diagnostic.detail,
            subject: diagnostic.subject, context: diagnostic.context,
            expression: diagnostic.expression, evaluationContext: diagnostic.evaluationContext,
            extra: DiagnosticExtraWrapper(wrappedExtra: diagnostic.extra))
        })
    }
    let extra = found.lazy
      .compactMap { $0.extra(as: HCLSyntax.FunctionCallFailure.self) }.first
    #expect(extra?.functionName == "boop")
    #expect(extra?.error.map { "\($0)" } == "the expected error")
  }
}
