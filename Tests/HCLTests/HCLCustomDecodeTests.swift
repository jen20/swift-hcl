// These tests use customdecode as a
// function parameter type of the native syntax.

import Cty
import HCL
import Testing

@Suite struct HCLCustomDecodeTests {
  @Test func expressionParameter() throws {
    // A function that gives the number of variables of its argument,
    // without its evaluation.
    let countVariables = CtyFunction(
      parameters: [CtyFunction.Parameter(name: "expr", type: HCLCustomDecode.expressionType)],
      returning: .number,
      implementation: { arguments, _ in
        .number(HCLCustomDecode.expression(from: arguments[0])!.variables.count)
      })
    let (expression, _) = HCLSyntax.parseExpression(
      Array("count(a + b.c + d)".utf8), filename: ""
    ).pair
    let (value, diagnostics) = expression.evaluate(
      in: HCLEvaluationContext(functions: ["count": countVariables])
    ).pair
    #expect(diagnostics.isEmpty)
    #expect(value == .number(3))

    let literal = HCLSyntax.LiteralValueExpression(value: .true)
    let wrapped = HCLCustomDecode.expressionValue(literal)
    #expect(
      HCLCustomDecode.expression(from: wrapped) as? HCLSyntax.LiteralValueExpression === literal)
    #expect(wrapped == HCLCustomDecode.expressionValue(literal))
    #expect(
      wrapped != HCLCustomDecode.expressionValue(HCLSyntax.LiteralValueExpression(value: .true)))
    #expect(HCLCustomDecode.expressionType.description == "expression")
  }

  @Test func expressionClosureParameter() throws {
    // A function that evaluates its argument with one more variable.
    let withX = CtyFunction(
      parameters: [
        CtyFunction.Parameter(name: "expr", type: HCLCustomDecode.expressionClosureType)
      ],
      returning: { _ in .dynamic },
      implementation: { arguments, _ in
        let closure = HCLCustomDecode.expressionClosure(from: arguments[0])!
        let variables: [String: CtyValue] = ["x": .number(10)]
        let context =
          closure.evaluationContext?.makeChild(variables: variables)
          ?? HCLEvaluationContext(variables: variables)
        return closure.expression.evaluate(in: context).value
      })
    let (expression, _) = HCLSyntax.parseExpression(
      Array("with_x(x + y)".utf8), filename: ""
    ).pair
    let (value, diagnostics) = expression.evaluate(
      in: HCLEvaluationContext(variables: ["y": .number(5)], functions: ["with_x": withX])
    ).pair
    #expect(diagnostics.isEmpty)
    #expect(value == .number(15))

    let literal = HCLSyntax.LiteralValueExpression(value: .true)
    let closure = HCLCustomDecode.ExpressionClosure(expression: literal, evaluationContext: nil)
    #expect(closure.value().value == .true)
    let wrapped = HCLCustomDecode.expressionClosureValue(closure)
    #expect(
      HCLCustomDecode.expressionClosure(from: wrapped)?.expression
        as? HCLSyntax.LiteralValueExpression === literal)
  }

  @Test("A closure value is equal only to itself and its copies")
  func expressionClosureEquality() {
    let closure = HCLCustomDecode.ExpressionClosure(
      expression: HCLSyntax.LiteralValueExpression(value: .true), evaluationContext: nil)
    let wrapped = HCLCustomDecode.expressionClosureValue(closure)
    let copy = wrapped
    #expect(wrapped == copy)
    #expect(wrapped != HCLCustomDecode.expressionClosureValue(closure))
  }

  @Test func decoderForType() {
    #expect(HCLCustomDecode.decoder(for: .string) == nil)
    #expect(HCLCustomDecode.decoder(for: .capsule("thing", Int.self)) == nil)
    let decoder = HCLCustomDecode.decoder(for: HCLCustomDecode.expressionType)
    let literal = HCLSyntax.LiteralValueExpression(value: .true)
    let decoded = decoder?(literal, nil).value ?? .dynamic
    #expect(
      HCLCustomDecode.expression(from: decoded) as? HCLSyntax.LiteralValueExpression === literal)
  }
}
