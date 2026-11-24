import Cty

extension HCLSyntax {
  /// An expression that makes a tuple from its elements: `[a, b, c]`.
  public final class TupleConstructorExpression: Expression, EvaluatingExpression {
    /// The expressions of the elements.
    public var expressions: [any Expression] { expressionsSlot.value }

    private let expressionsSlot: ReleaseSlot<[any Expression]>

    /// The range from the opening bracket to the closing bracket.
    public let range: HCLRange

    /// The range of the opening bracket.
    public let openRange: HCLRange

    /// Creates a tuple constructor expression.
    public init(
      expressions: [any Expression], range: HCLRange = .unknown, openRange: HCLRange = .unknown
    ) {
      self.expressionsSlot = ReleaseSlot(expressions)
      self.range = range
      self.openRange = openRange
    }

    func evaluate(_ context: HCLEvaluationContext?) -> Trampoline<Evaluation> {
      .later {
        var values: [CtyValue] = []
        values.reserveCapacity(self.expressions.count)
        var diagnostics = HCLDiagnostics()
        return Trampoline.forEach(self.expressions) { expression in
          return HCLSyntax.evaluate(expression, context).map { result in
            let (value, valueDiagnostics) = result.pair
            values.append(value)
            diagnostics.append(contentsOf: valueDiagnostics)
          }
        }.map { _ in HCLResult(CtyValue.tuple(values), diagnostics: diagnostics) }
      }
    }

    /// The range of the opening bracket.
    public var startRange: HCLRange { openRange }

    /// The child nodes, in order.
    public var children: [any Node] { expressions }
  }
}

extension HCLSyntax.TupleConstructorExpression {
  /// The expressions of the elements.
  public var staticElements: [any HCLExpression]? {
    expressions
  }
}
