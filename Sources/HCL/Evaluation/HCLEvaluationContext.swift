import Cty

/// An evaluation context: the variables and functions that an expression
/// can use, and a parent context whose variables and functions an inner
/// scope can extend.
///
/// An inner scope makes a child with ``makeChild(variables:functions:)``. A
/// child has a copy of its parent, so a later change to the parent does not
/// change the child.
public struct HCLEvaluationContext: Sendable {
  /// The variables, by name. `nil` means that expressions cannot use
  /// variables here, which gives a different diagnostic from an empty
  /// dictionary. A variable here hides one with the same name in a parent.
  public var variables: [String: CtyValue]?

  /// The functions, by name. `nil` means that expressions cannot call
  /// functions here, which gives a different diagnostic from an empty
  /// dictionary. A function here hides one with the same name in a parent.
  public var functions: [String: CtyFunction]?

  private var parentBox: ParentBox?

  /// A context with the given variables and functions and no parent.
  public init(variables: [String: CtyValue]? = nil, functions: [String: CtyFunction]? = nil) {
    self.variables = variables
    self.functions = functions
  }

  /// A new context whose parent is this context, with the given variables
  /// and functions.
  public func makeChild(
    variables: [String: CtyValue]? = nil, functions: [String: CtyFunction]? = nil
  ) -> HCLEvaluationContext {
    var child = HCLEvaluationContext(variables: variables, functions: functions)
    child.parentBox = ParentBox(self)
    return child
  }

  /// A child of `parent` with the given variables and functions, or a
  /// context with no parent if `parent` is `nil`. Inner scopes use it,
  /// because their outer context is optional.
  package static func child(
    of parent: HCLEvaluationContext?,
    variables: [String: CtyValue]? = nil, functions: [String: CtyFunction]? = nil
  ) -> HCLEvaluationContext {
    parent?.makeChild(variables: variables, functions: functions)
      ?? HCLEvaluationContext(variables: variables, functions: functions)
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
