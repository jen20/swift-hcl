import Cty

extension HCLSyntax {
  /// An expression that looks up a value in the evaluation context with an
  /// absolute traversal, such as `var.region`.
  public final class ScopeTraversalExpression: Expression, Sendable {
    /// The traversal, which starts with a root name.
    public let traversal: HCLTraversal

    /// The range of the traversal.
    public let range: HCLRange

    /// An expression from its traversal and its range.
    public init(traversal: HCLTraversal, range: HCLRange = .unknown) {
      self.traversal = traversal
      self.range = range
    }

    /// The result of the traversal in the context.
    public func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue> {
      var (value, diagnostics) = traversal.evaluate(in: context).pair
      setDiagnosticEvalContext(&diagnostics, self, context)
      return HCLResult(value, diagnostics: diagnostics)
    }

    /// The range of the whole traversal, from the root name to the last step.
    public var startRange: HCLRange { range }

    /// The child nodes, in order.
    public var children: [any Node] { [] }
  }

  /// An expression that applies a relative traversal to the value of
  /// another expression.
  public final class RelativeTraversalExpression: Expression, EvaluatingExpression {
    /// The expression whose value the traversal starts from.
    public var source: any Expression { sourceSlot.value }

    private let sourceSlot: ReleaseSlot<any Expression>

    /// The path from the value of the source.
    public let traversal: HCLRelativeTraversal

    /// The range from the start of the source to the end of the traversal.
    public let range: HCLRange

    /// Creates a relative traversal expression.
    public init(
      source: any Expression, traversal: HCLRelativeTraversal, range: HCLRange = .unknown
    ) {
      self.sourceSlot = ReleaseSlot(source)
      self.traversal = traversal
      self.range = range
    }

    func evaluate(_ context: HCLEvaluationContext?) -> Trampoline<Evaluation> {
      HCLSyntax.evaluate(source, context).map { result in
        let source = result.value
        var diagnostics = result.diagnostics
        var (value, traversalDiagnostics) = self.traversal.evaluate(from: source).pair
        setDiagnosticEvalContext(&traversalDiagnostics, self, context)
        diagnostics.append(contentsOf: traversalDiagnostics)
        return HCLResult(value, diagnostics: diagnostics)
      }
    }

    /// The range from the start of the source to the end of the traversal.
    public var startRange: HCLRange { range }

    /// The child nodes, in order.
    public var children: [any Node] { [source] }
  }
}

extension HCLSyntax.ScopeTraversalExpression {
  /// The traversal of the expression.
  public var staticTraversal: HCLTraversal? {
    traversal
  }
}

extension HCLSyntax.RelativeTraversalExpression {
  /// The traversal of the source followed by this traversal, if the source
  /// is a traversal.
  public var staticTraversal: HCLTraversal? {
    source.staticTraversal?.appending(contentsOf: traversal)
  }
}
