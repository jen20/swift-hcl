import Cty
import HCL

/// An expression in the content of a dynamic block: it evaluates the
/// wrapped expression with the iterator variables, and adds the marks of
/// the `for_each` value to the result.
struct ExpressionWrapper: HCLExpression {
  let expression: any HCLExpression
  let scope: IteratorScope

  /// The marks for the value of the expression. They are the marks of the
  /// `for_each` value of the dynamic block, because the nested
  /// expressions derive from it.
  let resultMarks: CtyValueMarks

  /// The variables of the wrapped expression, without the iterator
  /// variables that the wrapper gives.
  var variables: [HCLTraversal] {
    expression.variables.filter { !scope.contains($0.rootName) }
  }

  func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue> {
    // With no iterators, the given context is enough.
    let context = scope.isEmpty ? context : scope.evaluationContext(context)
    return expression.evaluate(in: context).map { $0.withMarks(resultMarks) }
  }

  var range: HCLRange { expression.range }

  var startRange: HCLRange { expression.startRange }

  var wrappedExpression: (any HCLExpression)? { expression }
}
