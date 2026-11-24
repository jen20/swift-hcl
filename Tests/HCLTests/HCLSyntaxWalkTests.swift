// A node type is named by its class name, such as "LiteralValueExpression".

import HCL
import Testing

private enum WalkMethod: Sendable {
  case enter, exit
}

private struct WalkCall: Equatable, Sendable, CustomStringConvertible {
  var method: WalkMethod
  var nodeType: String

  init(_ method: WalkMethod, _ nodeType: String) {
    self.method = method
    self.nodeType = nodeType
  }

  var description: String { "\(method) \(nodeType)" }
}

private struct TestVisitor: HCLSyntax.Visitor {
  var calls: [WalkCall] = []

  /// The type name of the nodes whose children the walk skips.
  var skipped: String?

  mutating func visit(_ node: any HCLSyntax.Node) -> HCLSyntax.VisitorContinuation {
    let name = String(describing: type(of: node))
    calls.append(WalkCall(.enter, name))
    return name == skipped ? .skipChildren : .visitChildren
  }

  mutating func visitPost(_ node: any HCLSyntax.Node) {
    calls.append(WalkCall(.exit, String(describing: type(of: node))))
  }
}

/// The enter and exit calls of a leaf node.
private func leaf(_ type: String) -> [WalkCall] {
  [WalkCall(.enter, type), WalkCall(.exit, type)]
}

/// The calls of a node around the calls of its children.
private func node(_ type: String, _ children: [WalkCall]...) -> [WalkCall] {
  [WalkCall(.enter, type)] + children.flatMap { $0 } + [WalkCall(.exit, type)]
}

private let literal = leaf("LiteralValueExpression")
private let scopeTraversal = leaf("ScopeTraversalExpression")
private let onePlusOne = node("BinaryOperationExpression", literal, literal)
private let xPlusOne = node("BinaryOperationExpression", scopeTraversal, literal)

private let walkCases: [(String, [WalkCall])] = [
  ("1", literal),
  ("foo", scopeTraversal),
  ("1 + 1", onePlusOne),
  ("(1 + 1)", node("ParenthesizedExpression", onePlusOne)),
  // The constant index is a step of the traversal.
  ("a[0]", scopeTraversal),
  // Not valid, but it parses and can be walked.
  ("0[foo]", node("IndexExpression", literal, scopeTraversal)),
  ("bar()", leaf("FunctionCallExpression")),
  ("bar(1, a)", node("FunctionCallExpression", literal, scopeTraversal)),
  (
    "bar(1, a)[0]",
    node("RelativeTraversalExpression", node("FunctionCallExpression", literal, scopeTraversal))
  ),
  (
    "[for x in foo: x + 1 if x < 10]",
    node(
      "ForExpression", scopeTraversal, node("ChildScope", xPlusOne),
      node("ChildScope", node("BinaryOperationExpression", scopeTraversal, literal)))
  ),
]

@Test("TestWalk", arguments: walkCases)
private func walk(_ source: String, _ want: [WalkCall]) throws {
  let (expression, parseDiagnostics) = HCLSyntax.parseExpression(
    Array(source.utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
  ).pair
  try #require(!parseDiagnostics.hasErrors, "\(parseDiagnostics)")
  var visitor = TestVisitor()
  expression.walk(&visitor)
  #expect(visitor.calls == want)

  // The descendants are the nodes after the first one, in visit order.
  let visited = want.filter { $0.method == .enter }.map(\.nodeType)
  #expect(
    expression.descendants.map { String(describing: type(of: $0)) } == Array(visited.dropFirst()))
}

@Test func skippedChildren() {
  let expression = HCLSyntax.parseExpression(Array("(1 + 1) + x".utf8), filename: "").value
  var visitor = TestVisitor(skipped: "ParenthesizedExpression")
  expression.walk(&visitor)
  #expect(
    visitor.calls
      == node("BinaryOperationExpression", leaf("ParenthesizedExpression"), scopeTraversal))
}
