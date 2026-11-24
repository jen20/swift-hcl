// An expression that has child expressions evaluates them on a heap stack,
// so deeply nested expressions do not overflow the stack.

import Cty

extension HCLSyntax {
  /// The result of an evaluation: a value and its diagnostics.
  typealias Evaluation = HCLResult<CtyValue>

  /// The evaluation of a child expression, for use inside the evaluation of
  /// its parent.
  ///
  /// An expression of this module with child expressions evaluates them
  /// through this function. One from outside the module, such as a test
  /// double, is evaluated by its `evaluate(in:)` method.
  static func evaluate(
    _ expression: any HCLExpression, _ context: HCLEvaluationContext?
  ) -> Trampoline<Evaluation> {
    .later {
      if let expression = expression as? any EvaluatingExpression {
        return expression.evaluate(context)
      }
      return .value(expression.evaluate(in: context))
    }
  }
}

/// An expression whose evaluation evaluates child expressions.
///
/// Its `evaluate(_:)` method evaluates each child with
/// ``HCLSyntax/evaluate(_:_:)`` and goes on with `then` or `map`. A
/// leaf expression, such as a literal, does not need this protocol.
protocol EvaluatingExpression: HCLSyntax.Expression {
  func evaluate(_ context: HCLEvaluationContext?) -> Trampoline<HCLSyntax.Evaluation>
}

extension EvaluatingExpression {
  /// The value of the expression in the context.
  public func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue> {
    evaluate(context).run()
  }
}
