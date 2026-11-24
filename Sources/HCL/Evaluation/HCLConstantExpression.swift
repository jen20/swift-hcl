import Cty

/// An expression that always gives the same value, with no diagnostics and
/// no variables.
///
/// Use it as a default for an expression that the configuration does not
/// give. Give it a range that a diagnostic can show, if there is one.
public struct HCLConstantExpression: HCLExpression {
  /// The value of the expression.
  public var value: CtyValue

  public var range: HCLRange

  /// An expression that gives the value.
  public init(_ value: CtyValue, range: HCLRange = .unknown) {
    self.value = value
    self.range = range
  }

  public func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue> {
    HCLResult(value)
  }

  public var variables: [HCLTraversal] { [] }

  public var startRange: HCLRange { range }
}
