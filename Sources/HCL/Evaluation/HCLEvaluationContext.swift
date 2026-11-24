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

  /// The values of the anonymous symbols of splat expressions
  /// in this context. The context holds them, so evaluations in different
  /// contexts stay apart. A child does not see the values of its parent.
  var anonymousSymbols: AnonymousSymbolBinding?

  /// Whether the values of the variables of this context lost their marks,
  /// as the iteration variables over a marked collection do. A diagnostic
  /// does not show such a value.
  private var hidesVariables = false

  /// Whether this context or an outer one hides its variables.
  private var hasHiddenVariables = false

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
    child.hasHiddenVariables = hasHiddenVariables
    return child
  }

  /// Hides the variables of this context from the text of diagnostics.
  mutating func hideVariables() {
    hidesVariables = true
    hasHiddenVariables = true
  }

  /// Whether a diagnostic must not show the variable, because its value
  /// lost its marks.
  func hidesVariable(_ name: String) -> Bool {
    guard hasHiddenVariables else { return false }
    var context: HCLEvaluationContext? = self
    while let current = context {
      if current.variables?[name] != nil { return current.hidesVariables }
      context = current.parent
    }
    return false
  }

  /// Whether the expression uses a variable that a diagnostic must not
  /// show.
  func hidesVariable(of expression: any HCLExpression) -> Bool {
    hasHiddenVariables && expression.variables.contains { hidesVariable($0.rootName) }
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

/// The value of an anonymous symbol, and the bindings that were there
/// before it. Each level of nested splat expressions adds its binding in
/// constant time.
final class AnonymousSymbolBinding: Sendable {
  let symbol: ObjectIdentifier
  let value: CtyValue
  let next: AnonymousSymbolBinding?

  init(_ symbol: ObjectIdentifier, _ value: CtyValue, next: AnonymousSymbolBinding?) {
    self.symbol = symbol
    self.value = value
    self.next = next
  }

  /// The value of the symbol, from the latest binding of it.
  static func value(
    of symbol: ObjectIdentifier, in bindings: AnonymousSymbolBinding?
  ) -> CtyValue? {
    var binding = bindings
    while let current = binding {
      if current.symbol == symbol {
        return current.value
      }
      binding = current.next
    }
    return nil
  }
}
