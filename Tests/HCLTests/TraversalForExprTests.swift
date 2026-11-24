// Each test expression forwards to ``HCLConstantExpression(_:range:)``.

import Cty
import HCL
import TestSupport
import Testing

/// The parts of an expression that the test expressions do not care about.
private protocol StaticTestExpression: HCLExpression {}

extension StaticTestExpression {
  func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue> {
    HCLConstantExpression(.dynamic, range: HCLRange.unknown).evaluate(in: context)
  }
  var variables: [HCLTraversal] { [] }
  var range: HCLRange { HCLRange.unknown }
  var startRange: HCLRange { HCLRange.unknown }
}

private struct AsTraversalSupported: StaticTestExpression {
  var rootName: String
  var staticTraversal: HCLTraversal? { HCLTraversal(rootName) }
}

private struct AsTraversalSupportedAttr: StaticTestExpression {
  var rootName: String
  var attributeName: String
  var staticTraversal: HCLTraversal? {
    HCLTraversal(rootName, path: [.attribute(attributeName)])
  }
}

private struct AsTraversalNotSupported: StaticTestExpression {}

private struct AsTraversalDeclined: StaticTestExpression {
  var staticTraversal: HCLTraversal? { nil }
}

private struct AsTraversalWrappedDelegated: StaticTestExpression {
  var original: any HCLExpression
  var wrappedExpression: (any HCLExpression)? { original }
}

private struct ExpressionCase: Sendable, CustomTestStringConvertible {
  var expression: any HCLExpression
  var want: String
  var index: Int
  var testDescription: String { "\(index)" }
}

private func cases(_ list: [(any HCLExpression, String)]) -> [ExpressionCase] {
  list.enumerated().map { ExpressionCase(expression: $1.0, want: $1.1, index: $0) }
}

private let absoluteCases = cases([
  (AsTraversalSupported(rootName: "foo"), "foo"),
  (AsTraversalNotSupported(), ""),
  (AsTraversalDeclined(), ""),
  (AsTraversalWrappedDelegated(original: AsTraversalSupported(rootName: "foo")), "foo"),
  (
    AsTraversalWrappedDelegated(
      original: AsTraversalWrappedDelegated(original: AsTraversalSupported(rootName: "foo"))),
    "foo"
  ),
])

@Test("TestAbsTraversalForExpr", arguments: absoluteCases)
private func absTraversalForExpr(_ test: ExpressionCase) throws {
  let (got, diagnostics) = result(try test.expression.requireStaticTraversal())
  if let got {
    #expect(test.want != "", "traversal was returned; want error")
    #expect(got.path.isEmpty)
    #expect(got.rootName == test.want)
  } else {
    #expect(diagnostics.hasErrors, "returned nil traversal without error diagnostics")
    #expect(test.want == "", "traversal was not returned; want root \(test.want)")
  }
}

private let relativeCases = cases([
  (AsTraversalSupported(rootName: "foo"), "foo"),
  (AsTraversalNotSupported(), ""),
  (AsTraversalDeclined(), ""),
])

@Test("TestRelTraversalForExpr", arguments: relativeCases)
private func relTraversalForExpr(_ test: ExpressionCase) throws {
  let (got, diagnostics) = result(try test.expression.requireStaticRelativeTraversal())
  if let got {
    #expect(test.want != "", "traversal was returned; want error")
    try #require(got.count == 1)
    guard case .attribute(let name, _) = got[0] else {
      Issue.record("first traversal step is \(got[0]); want an attribute step")
      return
    }
    #expect(name == test.want)
  } else {
    #expect(diagnostics.hasErrors, "returned nil traversal without error diagnostics")
    #expect(test.want == "", "traversal was not returned; want attribute \(test.want)")
  }
}

private let keywordCases = cases([
  (AsTraversalSupported(rootName: "foo"), "foo"),
  (AsTraversalSupportedAttr(rootName: "foo", attributeName: "bar"), ""),
  (AsTraversalNotSupported(), ""),
  (AsTraversalDeclined(), ""),
  (AsTraversalWrappedDelegated(original: AsTraversalSupported(rootName: "foo")), "foo"),
  (
    AsTraversalWrappedDelegated(
      original: AsTraversalWrappedDelegated(original: AsTraversalSupported(rootName: "foo"))),
    "foo"
  ),
])

@Test("TestExprAsKeyword", arguments: keywordCases)
private func exprAsKeyword(_ test: ExpressionCase) {
  // The expected value is an empty string where `staticKeyword` is nil.
  #expect((test.expression.staticKeyword ?? "") == test.want)
}
