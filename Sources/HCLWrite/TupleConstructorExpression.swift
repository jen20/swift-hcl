extension HCLWrite {
  /// A tuple constructor expression, such as `[a, b]`.
  public final class TupleConstructorExpression: Node, VariableSource {
    var expressions = NodeSet()

    override init() {}

    /// The elements of the tuple, in order.
    public var elements: [Expression] {
      expressions.list().compactMap { $0.content as? Expression }
    }

    func variableExpressions() -> [Expression] { elements }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      expressions.takeChildren(into: &stack)
    }
  }
}
