// These walks use a stack on the heap, not recursion.

extension HCLSyntax {
  /// A type that visits the nodes of a syntax tree.
  ///
  /// Pass a visitor to ``Node/walk(_:)``. A visitor keeps its results in its
  /// own properties.
  public protocol Visitor {
    /// Visits a node before its children, and says whether to visit them.
    mutating func visit(_ node: any Node) -> VisitorContinuation

    /// Visits a node after its children. It is also called for a node whose
    /// children were skipped. The default does nothing.
    mutating func visitPost(_ node: any Node)
  }

  /// What a walk does after a visit of a node.
  public enum VisitorContinuation: Hashable, Sendable {
    /// The walk visits the children of the node.
    case visitChildren

    /// The walk goes on after the children of the node.
    case skipChildren
  }

  /// The nodes below a node of a syntax tree, in depth-first order.
  public struct Descendants: Sequence, IteratorProtocol {
    private var stack: [any Node]

    fileprivate init(of node: any Node) {
      stack = node.children.reversed()
    }

    /// The next node, or `nil` at the end.
    public mutating func next() -> (any Node)? {
      guard let node = stack.popLast() else { return nil }
      stack.append(contentsOf: node.children.reversed())
      return node
    }
  }
}

extension HCLSyntax.Visitor {
  public mutating func visitPost(_ node: any HCLSyntax.Node) {}
}

extension HCLSyntax.Node {
  /// The nodes below this node, in depth-first order.
  public var descendants: HCLSyntax.Descendants {
    HCLSyntax.Descendants(of: self)
  }

  /// Walks the tree from this node in depth-first order.
  ///
  /// The walk calls ``HCLSyntax/Visitor/visit(_:)`` for a node, then walks
  /// its children, then calls ``HCLSyntax/Visitor/visitPost(_:)`` for the
  /// node.
  public func walk(_ visitor: inout some HCLSyntax.Visitor) {
    var stack: [WalkStep] = [.visit(self)]
    while let step = stack.popLast() {
      switch step {
      case .visit(let node):
        stack.append(.visitPost(node))
        if visitor.visit(node) == .visitChildren {
          stack.append(contentsOf: node.children.reversed().map { .visit($0) })
        }
      case .visitPost(let node):
        visitor.visitPost(node)
      }
    }
  }
}

/// A step of a walk that is still to do.
private enum WalkStep {
  case visit(any HCLSyntax.Node)
  case visitPost(any HCLSyntax.Node)
}
