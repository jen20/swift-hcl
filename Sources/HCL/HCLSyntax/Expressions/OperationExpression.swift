import Cty
import CtyStdlib

extension HCLSyntax {
  /// An operator with two operands. The raw value is the symbol.
  public enum BinaryOperator: String, Sendable, CaseIterable {
    case logicalOr = "||"
    case logicalAnd = "&&"
    case equal = "=="
    case notEqual = "!="
    case greaterThan = ">"
    case greaterThanOrEqual = ">="
    case lessThan = "<"
    case lessThanOrEqual = "<="
    case add = "+"
    case subtract = "-"
    case multiply = "*"
    case divide = "/"
    case modulo = "%"

    /// The function that gives the result from the two operands.
    var function: CtyFunction {
      switch self {
      case .logicalOr: .or
      case .logicalAnd: .and
      case .equal: .equal
      case .notEqual: .notEqual
      case .greaterThan: .greaterThan
      case .greaterThanOrEqual: .greaterThanOrEqualTo
      case .lessThan: .lessThan
      case .lessThanOrEqual: .lessThanOrEqualTo
      case .add: .add
      case .subtract: .subtract
      case .multiply: .multiply
      case .divide: .divide
      case .modulo: .modulo
      }
    }

    /// The type of the result.
    var resultType: CtyType {
      switch self {
      case .add, .subtract, .multiply, .divide, .modulo: .number
      default: .bool
      }
    }

    /// The operand value that decides the result of a logical operator on
    /// its own: `true` for `||` and `false` for `&&`.
    private var decidingOperand: Bool? {
      switch self {
      case .logicalOr: true
      case .logicalAnd: false
      default: nil
      }
    }

    /// The result that one operand decides, with the diagnostics of that
    /// operand, or `nil` if the evaluation must go on as usual.
    ///
    /// The values are unmarked and have the types of the parameters.
    func shortCircuit(lhs: Evaluation, rhs: Evaluation) -> Evaluation? {
      guard let deciding = decidingOperand else { return nil }
      let unknown = CtyValue.unknown(.bool).refinedAsNotNull()

      if !lhs.value.isKnown && !rhs.value.isKnown {
        // The left operand comes first, if it has no error. If it has one,
        // the right operand can have one too, and both are reported.
        return lhs.diagnostics.hasErrors
          ? nil : HCLResult(unknown, diagnostics: lhs.diagnostics)
      }

      for operand in [lhs, rhs] where operand.value.isKnown {
        if isTrue(operand.value) == deciding {
          return HCLResult(.bool(deciding), diagnostics: operand.diagnostics)
        }
      }

      // A known operand did not decide, so an unknown one does.
      for operand in [lhs, rhs] where !operand.value.isKnown {
        return HCLResult(unknown, diagnostics: operand.diagnostics)
      }
      return nil
    }

    /// The operators by token type, in groups of equal precedence. The
    /// group with the lowest precedence is first. The operators of a group
    /// associate from left to right.
    static let precedenceGroups: [[TokenType: BinaryOperator]] = [
      [.or: .logicalOr],
      [.and: .logicalAnd],
      [.doubleEqual: .equal, .notEqual: .notEqual],
      [
        .greaterThan: .greaterThan, .greaterThanOrEqual: .greaterThanOrEqual,
        .lessThan: .lessThan, .lessThanOrEqual: .lessThanOrEqual,
      ],
      [.plus: .add, .minus: .subtract],
      [.star: .multiply, .slash: .divide, .percent: .modulo],
    ]
  }

  /// An operator with one operand. The raw value is the symbol.
  public enum UnaryOperator: String, Sendable, CaseIterable {
    case logicalNot = "!"
    case negate = "-"

    /// The function that gives the result from the operand.
    var function: CtyFunction {
      switch self {
      case .logicalNot: .not
      case .negate: .negate
      }
    }

    /// The type of the result.
    var resultType: CtyType {
      switch self {
      case .logicalNot: .bool
      case .negate: .number
      }
    }
  }
}

extension HCLSyntax {
  /// The start range of an expression. This loop goes down
  /// through the expressions whose start range is that of a child, so long
  /// chains of operators do not recurse.
  static func startRange(of expression: any Expression) -> HCLRange {
    var inner = expression
    while true {
      switch inner {
      case let binary as BinaryOperationExpression: inner = binary.lhs
      case let conditional as ConditionalExpression: inner = conditional.condition
      case let parentheses as ParenthesizedExpression: inner = parentheses.expression
      case let key as ObjectConstructorKeyExpression: inner = key.wrapped
      case let template as TemplateExpression:
        // A parsed template always has a first part.
        guard let first = template.parts.first else { return template.range }
        inner = first
      case let join as TemplateJoinExpression: inner = join.tuple
      default: return inner.startRange
      }
    }
  }
}

/// Whether a bool that is known and unmarked is true: a null value is not
/// true.
func isTrue(_ value: CtyValue) -> Bool {
  value.isEqual(to: .true).boolValue
}

extension HCLSyntax {
  /// An expression with a binary operator.
  public final class BinaryOperationExpression: Expression, EvaluatingExpression {
    /// The left operand.
    public var lhs: any Expression { lhsSlot.value }

    private let lhsSlot: ReleaseSlot<any Expression>

    /// The operator.
    public let `operator`: BinaryOperator

    /// The right operand.
    public var rhs: any Expression { rhsSlot.value }

    private let rhsSlot: ReleaseSlot<any Expression>

    /// The range from the start of the left operand to the end of the right
    /// operand.
    public let range: HCLRange

    /// Creates a binary operation expression.
    public init(
      lhs: any Expression, operator: BinaryOperator, rhs: any Expression, range: HCLRange = .unknown
    ) {
      self.lhsSlot = ReleaseSlot(lhs)
      self.`operator` = `operator`
      self.rhsSlot = ReleaseSlot(rhs)
      self.range = range
    }

    func evaluate(_ context: HCLEvaluationContext?) -> Trampoline<Evaluation> {
      HCLSyntax.evaluate(lhs, context).then { lhsResult in
        HCLSyntax.evaluate(self.rhs, context).map { rhsResult in
          self.finish(lhsResult, rhsResult, context)
        }
      }
    }

    private func finish(
      _ lhsResult: Evaluation, _ rhsResult: Evaluation, _ context: HCLEvaluationContext?
    ) -> Evaluation {
      // The function takes exactly two arguments.
      let function = self.operator.function
      let parameters = function.parameters
      var diagnostics = HCLDiagnostics()

      var lhsValue = CtyValue.dynamic
      do {
        lhsValue = try lhsResult.value.converted(to: parameters[0].type)
      } catch {
        diagnostics.append(
          .error(
            "Invalid operand",
            detail: "Unsuitable value for left operand: \(error).",
            subject: lhs.range, context: range, expression: lhs, evaluationContext: context))
      }

      var rhsValue = CtyValue.dynamic
      do {
        rhsValue = try rhsResult.value.converted(to: parameters[1].type)
      } catch {
        diagnostics.append(
          .error(
            "Invalid operand",
            detail: "Unsuitable value for right operand: \(error).",
            subject: rhs.range, context: range, expression: rhs, evaluationContext: context))
      }

      // The diagnostics so far are only conversion errors, which cover
      // operands of the wrong type.
      if diagnostics.hasErrors {
        // The other diagnostics may help too. They stay apart up to here
        // for the short circuit.
        diagnostics.append(contentsOf: lhsResult.diagnostics)
        diagnostics.append(contentsOf: rhsResult.diagnostics)
        return HCLResult(.unknown(self.operator.resultType), diagnostics: diagnostics)
      }

      let (unmarkedLHS, lhsMarks) = lhsValue.unmarked()
      let (unmarkedRHS, rhsMarks) = rhsValue.unmarked()

      if let forced = self.operator.shortCircuit(
        lhs: HCLResult(unmarkedLHS, diagnostics: lhsResult.diagnostics),
        rhs: HCLResult(unmarkedRHS, diagnostics: rhsResult.diagnostics))
      {
        // The result has only the diagnostics of the side that decided it,
        // as a conditional expression drops the diagnostics of the branch it
        // does not take.
        return HCLResult(
          forced.value.withMarks(lhsMarks, rhsMarks), diagnostics: forced.diagnostics)
      }

      diagnostics.append(contentsOf: lhsResult.diagnostics)
      diagnostics.append(contentsOf: rhsResult.diagnostics)
      if diagnostics.hasErrors {
        // A call now would likely give confusing duplicate diagnostics.
        return HCLResult(
          CtyValue.unknown(self.operator.resultType).withMarks(lhsMarks, rhsMarks),
          diagnostics: diagnostics)
      }

      do {
        let result = try function.call([unmarkedLHS, unmarkedRHS])
        return HCLResult(result.withMarks(lhsMarks, rhsMarks), diagnostics: diagnostics)
      } catch {
        diagnostics.append(
          .error(
            "Operation failed",
            detail: "Error during operation: \(error).",
            subject: range, expression: self, evaluationContext: context))
        return HCLResult(.unknown(self.operator.resultType), diagnostics: diagnostics)
      }
    }

    /// The start range of the left operand.
    public var startRange: HCLRange {
      HCLSyntax.startRange(of: lhs)
    }

    /// The child nodes, in order.
    public var children: [any Node] { [lhs, rhs] }
  }

  /// An expression with a unary operator.
  public final class UnaryOperationExpression: Expression, EvaluatingExpression {
    /// The operator.
    public let `operator`: UnaryOperator

    /// The operand.
    public var operand: any Expression { operandSlot.value }

    private let operandSlot: ReleaseSlot<any Expression>

    /// The range from the operator symbol to the end of the operand.
    public let range: HCLRange

    /// The range of the operator symbol.
    public let symbolRange: HCLRange

    /// Creates a unary operation expression.
    public init(
      operator: UnaryOperator, operand: any Expression, range: HCLRange = .unknown,
      symbolRange: HCLRange = .unknown
    ) {
      self.`operator` = `operator`
      self.operandSlot = ReleaseSlot(operand)
      self.range = range
      self.symbolRange = symbolRange
    }

    func evaluate(_ context: HCLEvaluationContext?) -> Trampoline<Evaluation> {
      HCLSyntax.evaluate(operand, context).map { result in
        let (given, operandDiagnostics) = result.pair
        // The function takes exactly one argument.
        let function = self.operator.function
        var diagnostics = operandDiagnostics

        var value = CtyValue.dynamic
        do {
          value = try given.converted(to: function.parameters[0].type)
        } catch {
          diagnostics.append(
            .error(
              "Invalid operand",
              detail: "Unsuitable value for unary operand: \(error).",
              subject: self.operand.range, context: self.range, expression: self.operand,
              evaluationContext: context))
        }

        if diagnostics.hasErrors {
          // A call now would likely give a confusing duplicate diagnostic.
          return HCLResult(.unknown(self.operator.resultType), diagnostics: diagnostics)
        }

        do {
          return HCLResult(try function.call([value]), diagnostics: diagnostics)
        } catch {
          diagnostics.append(
            .error(
              "Operation failed",
              detail: "Error during operation: \(error).",
              subject: self.range, expression: self, evaluationContext: context))
          return HCLResult(.unknown(self.operator.resultType), diagnostics: diagnostics)
        }
      }
    }

    /// The range of the operator symbol.
    public var startRange: HCLRange { symbolRange }

    /// The child nodes, in order.
    public var children: [any Node] { [operand] }
  }
}
