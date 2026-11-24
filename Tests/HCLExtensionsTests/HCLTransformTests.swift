// The tests compare the attributes with ==. The mock expressions are
// Equatable, as in Tests/HCLTestTests/MockTests.swift.

import Cty
import HCL
import HCLExtensions
import HCLTest
import Testing

// MARK: - Comparison helpers

extension Equatable {
  fileprivate func isEqual(to other: Any) -> Bool {
    (other as? Self) == self
  }
}

/// Whether two expressions are equal mock expressions.
private func sameExpression(_ a: any HCLExpression, _ b: any HCLExpression) -> Bool {
  guard let a = a as? any Equatable else { return false }
  return a.isEqual(to: b)
}

private func sameAttributes(_ a: [String: HCLAttribute], _ b: [String: HCLAttribute]) -> Bool {
  guard Set(a.keys) == Set(b.keys) else { return false }
  return a.allSatisfy { name, attribute in
    let other = b[name]!
    return attribute.name == other.name && attribute.range == other.range
      && attribute.nameRange == other.nameRange
      && sameExpression(attribute.expression, other.expression)
  }
}

// MARK: - Tests

@Suite struct HCLTransformTests {
  @Test("TestDeep") func deep() throws {
    let testTransform = { @Sendable (body: any HCLBody) -> any HCLBody in
      let (partial, diagnostics) = body.partialContent(
        matching: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "remove")])
      ).pair
      let remain = partial.remainder
      return remain.reporting(diagnostics)
    }

    let source = HCLMockBody(
      HCLBodyContent(
        attributes: [String: HCLAttribute](mocking: ["true": HCLMockLiteralExpression(.true)]),
        blocks: [
          HCLBlock(type: "remove", body: HCLMergedBody([])),
          HCLBlock(
            type: "child",
            body: HCLMockBody(
              HCLBodyContent(blocks: [HCLBlock(type: "remove", body: HCLMergedBody([]))]))),
        ]))

    let wrapped = source.transformingBodies(testTransform)

    let (rootContent, diagnostics) = wrapped.content(
      matching: HCLBodySchema(
        attributes: [HCLAttributeSchema(name: "true")],
        blocks: [HCLBlockHeaderSchema(type: "child")])
    ).pair
    #expect(
      diagnostics.isEmpty,
      "unexpected diagnostics for root content\n\(diagnostics.map { "- \($0)" })")

    let wantAttributes = [String: HCLAttribute](mocking: ["true": HCLMockLiteralExpression(.true)])
    #expect(
      sameAttributes(rootContent.attributes, wantAttributes),
      "wrong root attributes\ngot:  \(rootContent.attributes)\nwant: \(wantAttributes)")

    try #require(
      rootContent.blocks.count == 1,
      "wrong number of root blocks \(rootContent.blocks.count); want 1")
    #expect(rootContent.blocks[0].type == "child")

    let childBlock = rootContent.blocks[0]
    let (childContent, childDiagnostics) = childBlock.body.content(matching: HCLBodySchema()).pair
    #expect(
      childDiagnostics.isEmpty,
      "unexpected diagnostics for child content\n\(childDiagnostics.map { "- \($0)" })")
    #expect(childContent.attributes.isEmpty, "unexpected attributes in child content")
    #expect(childContent.blocks.isEmpty, "unexpected blocks in child content")
  }
}
