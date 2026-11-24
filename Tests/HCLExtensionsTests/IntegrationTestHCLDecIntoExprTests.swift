import Cty
import HCL
import Testing

// TestHCLDecDecodeToExpr tests hcldec's support for types with custom
// expression decoding rules and the two expression capsule types of
// customdecode, which work together with cty.
@Test("TestHCLDecDecodeToExpr")
func hclDecDecodeToExpr() throws {
  // "a" is captured as an expression, without its evaluation context.
  // "b" is captured as an expression closure, with the context. "c"
  // checks that a normal type still decodes by evaluation.
  let input = """

    a = foo
    b = foo
    c = "hello"

    """
  let (file, parseDiagnostics) = HCLSyntax.parseConfiguration(Array(input.utf8), filename: "").pair
  try #require(!parseDiagnostics.hasErrors, "unexpected problems: \(parseDiagnostics)")

  let spec: HCLSpec = [
    "a": .attribute("a", as: HCLCustomDecode.expressionType, isRequired: true),
    "b": .attribute("b", as: HCLCustomDecode.expressionClosureType, isRequired: true),
    "c": .attribute("c", as: .string, isRequired: true),
  ]
  let context = HCLEvaluationContext(variables: ["foo": .string("foo value")])
  let (object, diagnostics) = spec.decode(file.body, in: context).pair
  try #require(!diagnostics.hasErrors, "unexpected problems: \(diagnostics)")

  let a = object.attribute(named: "a")
  let b = object.attribute(named: "b")
  let c = object.attribute(named: "c")
  try #require(a.type == HCLCustomDecode.expressionType, "wrong type for 'a'")
  try #require(b.type == HCLCustomDecode.expressionClosureType, "wrong type for 'b'")
  try #require(c.type == .string, "wrong type for 'c'")

  let aExpression = try #require(
    HCLCustomDecode.expression(from: a) as? HCLSyntax.ScopeTraversalExpression)
  let range = HCLRange(
    filename: "", start: HCLPosition(line: 2, column: 5, byte: 5),
    end: HCLPosition(line: 2, column: 8, byte: 8))
  #expect(aExpression.range == range)
  #expect(aExpression.traversal == HCLTraversal("foo", range: range))

  let bClosure = try #require(HCLCustomDecode.expressionClosure(from: b))
  let (bValue, bDiagnostics) = bClosure.value().pair
  try #require(!bDiagnostics.hasErrors, "unexpected problems: \(bDiagnostics)")
  #expect(bValue == .string("foo value"), "wrong 'b' result")

  #expect(c == .string("hello"), "wrong 'c'")

  // The expression of a closure can also be evaluated in a context
  // derived from the captured one, with more local variables or
  // functions, for example.
  let derived = try #require(bClosure.evaluationContext).makeChild(
    variables: ["foo": .string("overridden foo value")])
  let (bValue2, bDiagnostics2) = bClosure.expression.evaluate(in: derived).pair
  try #require(!bDiagnostics2.hasErrors, "unexpected problems: \(bDiagnostics2)")
  #expect(bValue2 == .string("overridden foo value"), "wrong 'b' result with derived EvalContext")
}
