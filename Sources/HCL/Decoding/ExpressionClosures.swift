import Cty

extension HCLCustomDecode {
  /// A capsule type whose values are expressions, unevaluated.
  ///
  /// It implements ``customExpressionDecoder``, so a function parameter of
  /// this type gets the expression of its argument.
  ///
  /// Two values are equal only if they hold the same expression object.
  public static let expressionType = expressions.type

  private static let expressions = CtyCapsule<any HCLExpression>(
    "expression",
    operations: .init(
      areEqual: sameExpression,
      extensionData: { key in
        guard key as? ExtensionKey == .customExpressionDecoder else { return nil }
        let decoder: DecoderFunction = { expression, _ in HCLResult(expressionValue(expression)) }
        return decoder
      }))

  /// A value of ``expressionType`` that holds the expression.
  public static func expressionValue(_ expression: any HCLExpression) -> CtyValue {
    expressions(expression)
  }

  /// The expression of a value of ``expressionType``, or `nil` if the value
  /// is of another type, or is null, unknown or marked.
  public static func expression(from value: CtyValue) -> (any HCLExpression)? {
    expressions.wrappedValue(of: value)
  }

  /// An expression together with the evaluation context to evaluate it
  /// in.
  public struct ExpressionClosure: Sendable {
    /// The expression.
    public var expression: any HCLExpression

    /// The evaluation context to evaluate the expression in, or `nil` for none.
    public var evaluationContext: HCLEvaluationContext?

    /// A closure from its expression and its evaluation context.
    public init(expression: any HCLExpression, evaluationContext: HCLEvaluationContext?) {
      self.expression = expression
      self.evaluationContext = evaluationContext
    }

    /// The value of the expression in the context.
    public func value() -> HCLResult<CtyValue> {
      expression.evaluate(in: evaluationContext)
    }
  }

  /// A capsule type whose values are expressions with the evaluation
  /// context of the place where they were decoded.
  ///
  /// It implements ``customExpressionDecoder``, so a function parameter of
  /// this type gets the expression of its argument and the context of the
  /// call, and can evaluate the expression later, perhaps in a child
  /// context.
  ///
  /// Each call of ``expressionClosureValue(_:)`` makes a new value, which is
  /// equal only to itself and its copies.
  public static let expressionClosureType = expressionClosures.type

  private static let expressionClosures = CtyCapsule<ExpressionClosure>(
    "expression closure",
    operations: .init(
      extensionData: { key in
        guard key as? ExtensionKey == .customExpressionDecoder else { return nil }
        let decoder: DecoderFunction = { expression, context in
          HCLResult(
            expressionClosureValue(
              ExpressionClosure(expression: expression, evaluationContext: context)))
        }
        return decoder
      }))

  /// A value of ``expressionClosureType`` that holds the closure.
  public static func expressionClosureValue(_ closure: ExpressionClosure) -> CtyValue {
    expressionClosures(closure)
  }

  /// The closure of a value of ``expressionClosureType``, or `nil` if the
  /// value is of another type, or is null, unknown or marked.
  public static func expressionClosure(from value: CtyValue) -> ExpressionClosure? {
    expressionClosures.wrappedValue(of: value)
  }
}

/// Whether two expressions are the same object.
@Sendable private func sameExpression(_ a: any HCLExpression, _ b: any HCLExpression) -> Bool {
  guard type(of: a) is AnyClass, type(of: b) is AnyClass else { return false }
  return (a as AnyObject) === (b as AnyObject)
}
