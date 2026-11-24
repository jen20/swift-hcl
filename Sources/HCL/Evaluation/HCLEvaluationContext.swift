import Cty

/// An evaluation context: the variables that an expression can use, and a
/// parent context whose variables an inner scope can extend.
///
/// An inner scope makes a child with ``makeChild(variables:)``. A
/// child has a copy of its parent, so a later change to the parent does not
/// change the child.
public struct HCLEvaluationContext: Sendable {
  /// The variables, by name. `nil` means that expressions cannot use
  /// variables here, which gives a different diagnostic from an empty
  /// dictionary. A variable here hides one with the same name in a parent.
  public var variables: [String: CtyValue]?

  private var parentBox: ParentBox?

  /// A context with the given variables and no parent.
  public init(variables: [String: CtyValue]? = nil) {
    self.variables = variables
  }

  /// A new context whose parent is this context, with the given variables.
  public func makeChild(variables: [String: CtyValue]? = nil) -> HCLEvaluationContext {
    var child = HCLEvaluationContext(variables: variables)
    child.parentBox = ParentBox(self)
    return child
  }

  /// The parent of this context, or `nil` if it has none.
  public var parent: HCLEvaluationContext? {
    parentBox?.context
  }
}

/// A box that lets a context hold its parent.
///
/// It is a class because a struct cannot contain itself.
private final class ParentBox: Sendable {
  let context: HCLEvaluationContext

  init(_ context: HCLEvaluationContext) {
    self.context = context
  }
}
