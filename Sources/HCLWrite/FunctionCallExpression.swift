extension HCLWrite {
  /// A function call expression, such as `upper(name)`.
  public final class FunctionCallExpression: Node, VariableSource {
    /// The name of the function.
    public let name: String

    var argumentNodes = NodeSet()

    /// Whether `...` follows the last argument, which passes each of its
    /// elements as an argument.
    public internal(set) var expandsLastArgument = false

    /// The arguments of the call, in order.
    public var arguments: [Expression] {
      argumentNodes.list().compactMap { $0.content as? Expression }
    }

    init(name: String) {
      self.name = name
    }

    func variableExpressions() -> [Expression] { arguments }

    override func takeChildren(into stack: inout [AnyObject]) {
      super.takeChildren(into: &stack)
      argumentNodes.takeChildren(into: &stack)
    }
  }
}
