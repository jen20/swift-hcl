import Cty

extension HCLSyntax {
  /// An expression of the native syntax: a node of the syntax tree that
  /// gives a value.
  ///
  /// Only the types of this module can conform to the protocol, because the
  /// evaluation must know each type. For an expression of your own, conform
  /// to ``HCLExpression``.
  public protocol Expression: Node, HCLExpression {}

  /// An expression in grouping parentheses.
  ///
  /// The parser already applies the precedence of the parentheses. This node
  /// only keeps the range of the parentheses. Everything else passes through
  /// to the expression inside.
  public final class ParenthesizedExpression: Expression, EvaluatingExpression {
    /// The expression inside the parentheses.
    public var expression: any Expression { expressionSlot.value }

    private let expressionSlot: ReleaseSlot<any Expression>

    /// The range of the parentheses and what is inside them.
    public let range: HCLRange

    /// Creates a parenthesized expression.
    public init(expression: any Expression, range: HCLRange) {
      self.expressionSlot = ReleaseSlot(expression)
      self.range = range
    }

    func evaluate(_ context: HCLEvaluationContext?) -> Trampoline<Evaluation> {
      HCLSyntax.evaluate(expression, context)
    }

    /// The start range of the expression inside.
    public var startRange: HCLRange {
      HCLSyntax.startRange(of: expression)
    }

    /// The child nodes, in order.
    public var children: [any Node] { [expression] }
  }

  /// An expression that always gives the same value.
  public final class LiteralValueExpression: Expression, Sendable {
    /// The value.
    public let value: CtyValue

    /// The range of the literal.
    public let range: HCLRange

    /// A literal from its value and its range.
    public init(value: CtyValue, range: HCLRange = .unknown) {
      self.value = value
      self.range = range
    }

    /// The value, with no diagnostics.
    public func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue> {
      HCLResult(value)
    }

    /// The range of the whole literal.
    public var startRange: HCLRange { range }

    /// The child nodes, in order.
    public var children: [any Node] { [] }
  }

  /// A placeholder for an expression that could not be parsed. Its value
  /// is the placeholder value, with the parse diagnostics.
  public final class SyntaxErrorExpression: Expression, Sendable {
    /// The value of the expression.
    public let placeholder: CtyValue

    /// The diagnostics of the parse error.
    public let parseDiagnostics: HCLDiagnostics

    /// The range of the source text that could not be parsed.
    public let range: HCLRange

    /// Creates a syntax error placeholder expression.
    public init(
      placeholder: CtyValue, parseDiagnostics: HCLDiagnostics, range: HCLRange = .unknown
    ) {
      self.placeholder = placeholder
      self.parseDiagnostics = parseDiagnostics
      self.range = range
    }

    /// The placeholder value and the parse diagnostics.
    public func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue> {
      HCLResult(placeholder, diagnostics: parseDiagnostics)
    }

    /// The range of the source text that could not be parsed.
    public var startRange: HCLRange { range }

    /// The child nodes, in order.
    public var children: [any Node] { [] }
  }
}

extension HCLSyntax.LiteralValueExpression {
  /// The keyword that the parser read as this literal: `null`, `true` or
  /// `false`, as a traversal with no path. Any other value is not
  /// a traversal.
  ///
  /// Traversal syntax has no keywords, so these names are variables there.
  /// The parser makes a null literal only of the dynamic type, from
  /// the keyword `null`.
  public var staticTraversal: HCLTraversal? {
    let name: String
    if value.isNull {
      name = "null"
    } else if value == .true {
      name = "true"
    } else if value == .false {
      name = "false"
    } else {
      return nil
    }
    return HCLTraversal(name, range: range)
  }
}
