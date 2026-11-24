import Cty

extension HCLSyntax.Expression {
  /// The variables that the expression uses: each absolute traversal in
  /// it, in source order.
  ///
  /// A traversal that starts with a local name, such as the iteration
  /// variable of a `for` expression, is left out. The result has only the
  /// names that the evaluation context must have.
  public var variables: [HCLTraversal] {
    var visitor = HCLSyntax.VariablesVisitor()
    walk(&visitor)
    return visitor.variables
  }
}

extension HCLSyntax {
  /// A visitor that collects each root scope traversal.
  ///
  /// A count for each local name makes the search of the local scopes one
  /// lookup, so a deep nesting of `for` expressions does not take time in
  /// the square of the depth.
  fileprivate struct VariablesVisitor: Visitor {
    var variables: [HCLTraversal] = []

    /// For each local name, the number of active scopes that have it.
    var localNames: [String: Int] = [:]

    mutating func visit(_ node: any Node) -> VisitorContinuation {
      switch node {
      case let traversal as ScopeTraversalExpression:
        // A local name is not a name of the root scope.
        if localNames[traversal.traversal.rootName, default: 0] == 0 {
          variables.append(traversal.traversal)
        }
      case let scope as ChildScope:
        for name in scope.localNames {
          localNames[name, default: 0] += 1
        }
      default:
        break
      }
      return .visitChildren
    }

    mutating func visitPost(_ node: any Node) {
      if let scope = node as? ChildScope {
        // The walk leaves the nodes in the reverse order.
        for name in scope.localNames {
          localNames[name, default: 0] -= 1
        }
      }
    }
  }

  /// A node that a walk visits to show that its expression is evaluated in
  /// a child scope, whose local names hide names of the parent scope.
  ///
  /// It is not part of the syntax tree. A walk makes it on the fly, such
  /// as for the key, value and condition of a `for` expression. To change
  /// the tree, change the node that made the scope, or the expression in
  /// the scope.
  public final class ChildScope: Node, Sendable {
    /// The names that are local to the scope.
    public let localNames: Set<String>

    /// The expression in the scope.
    public var expression: any Expression { expressionSlot.value }

    private let expressionSlot: ReleaseSlot<any Expression>

    init(localNames: Set<String>, expression: any Expression) {
      self.localNames = localNames
      self.expressionSlot = ReleaseSlot(expression)
    }

    /// The range of the expression in the scope.
    public var range: HCLRange { expression.range }

    /// The child nodes, in order.
    public var children: [any Node] { [expression] }
  }
}
