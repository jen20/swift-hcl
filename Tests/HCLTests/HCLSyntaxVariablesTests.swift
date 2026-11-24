// Each case is named by its index.

import Cty
import HCL
import Testing

private func scope(
  _ rootName: String, _ path: HCLTraversalStep...
) -> HCLSyntax.ScopeTraversalExpression {
  HCLSyntax.ScopeTraversalExpression(traversal: HCLTraversal(rootName, path: .init(path)))
}

private func root(_ name: String) -> HCLSyntax.ScopeTraversalExpression {
  scope(name)
}

private let variablesCases: [(any HCLSyntax.Expression, [HCLTraversal])] = [
  (HCLSyntax.LiteralValueExpression(value: .true), []),
  (root("foo"), [HCLTraversal("foo")]),
  (
    HCLSyntax.BinaryOperationExpression(lhs: root("foo"), operator: .add, rhs: root("bar")),
    [HCLTraversal("foo"), HCLTraversal("bar")]
  ),
  (
    HCLSyntax.UnaryOperationExpression(operator: .negate, operand: root("foo")),
    [HCLTraversal("foo")]
  ),
  (
    HCLSyntax.ConditionalExpression(
      condition: root("foo"), trueResult: root("bar"), falseResult: root("baz")),
    [HCLTraversal("foo"), HCLTraversal("bar"), HCLTraversal("baz")]
  ),
  (
    HCLSyntax.ForExpression(
      keyVariable: "k", valueVariable: "v", collectionExpression: root("foo"),
      keyExpression: HCLSyntax.BinaryOperationExpression(
        lhs: root("k"), operator: .add, rhs: root("bar")),
      valueExpression: HCLSyntax.BinaryOperationExpression(
        lhs: root("v"), operator: .add, rhs: root("baz")),
      conditionExpression: HCLSyntax.BinaryOperationExpression(
        lhs: root("k"), operator: .lessThan, rhs: root("limit"))),
    [HCLTraversal("foo"), HCLTraversal("bar"), HCLTraversal("baz"), HCLTraversal("limit")]
  ),
  (
    scope(
      "data", .attribute("null_data_source"), .attribute("multi"),
      .index(.number(0.0))),
    [
      HCLTraversal(
        "data", path: [.attribute("null_data_source"), .attribute("multi"), .index(.number(0.0))])
    ]
  ),
  (
    HCLSyntax.RelativeTraversalExpression(
      source: HCLSyntax.FunctionCallExpression(
        name: "sort",
        arguments: [
          scope(
            "data", .attribute("null_data_source"), .attribute("multi"))
        ]),
      traversal: [.index(.number(0.0))]),
    [HCLTraversal("data", path: [.attribute("null_data_source"), .attribute("multi")])]
  ),
]

@Test(
  "TestVariables",
  arguments: variablesCases.enumerated().map { ($0.offset, $0.element.0, $0.element.1) })
private func variables(_ index: Int, _ expression: any HCLSyntax.Expression, _ want: [HCLTraversal])
{
  #expect(expression.variables == want)
  #expect(expression.variables == want)
}
