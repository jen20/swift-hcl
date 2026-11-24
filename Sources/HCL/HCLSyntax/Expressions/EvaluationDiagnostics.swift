extension HCLSyntax {
  /// Sets the expression and the evaluation context of each diagnostic
  /// that has no expression yet. An expression applies it to the
  /// diagnostics of a deeper part as the evaluation returns.
  static func setDiagnosticEvalContext(
    _ diagnostics: inout HCLDiagnostics, _ expression: any HCLExpression,
    _ context: HCLEvaluationContext?
  ) {
    for index in diagnostics.indices where diagnostics[index].expression == nil {
      diagnostics[index].expression = expression
      diagnostics[index].evaluationContext = context
    }
  }
}
