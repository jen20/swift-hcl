// Tests of the bodies with diagnostics.

import Cty
import HCL
import HCLExtensions
import HCLTest
import Testing

private let errorDiagnostic = HCLDiagnostic(
  severity: .error, summary: "Broken", detail: "It broke.")
private let warningDiagnostic = HCLDiagnostic(
  severity: .warning, summary: "Odd", detail: "It is odd.")

/// A body with one attribute, `a`, and a block of type `b`.
private let source = HCLMockBody(
  HCLBodyContent(
    attributes: [String: HCLAttribute](mocking: ["a": HCLMockLiteralExpression(.true)]),
    blocks: [HCLBlock(type: "b", body: HCLMergedBody([]))],
    missingItemRange: HCLRange(filename: "source.hcl")))

@Suite struct HCLTransformExtraTests {
  @Test func errorBodyGivesItsDiagnostics() {
    let body = HCLInvalidBody([errorDiagnostic])

    let (content, diagnostics) = body.content(matching: HCLBodySchema()).pair
    #expect(diagnostics.map(\.summary) == ["Broken"])
    #expect(content.attributes.isEmpty && content.blocks.isEmpty)
    #expect(content.missingItemRange.isUnknown)

    let (partial, partialDiagnostics) = body.partialContent(matching: HCLBodySchema()).pair
    let remain = partial.remainder
    #expect(partialDiagnostics.map(\.summary) == ["Broken"])
    #expect(remain.attributesOnly().diagnostics.map(\.summary) == ["Broken"])

    let (attributes, attributeDiagnostics) = body.attributesOnly().pair
    #expect(attributes.isEmpty)
    #expect(attributeDiagnostics.map(\.summary) == ["Broken"])
  }

  @Test func bodyWithErrorsDoesNotReadTheWrappedBody() {
    let body = source.reporting([warningDiagnostic, errorDiagnostic])
    let (content, diagnostics) = body.content(matching: HCLBodySchema()).pair
    #expect(diagnostics.map(\.summary) == ["Odd", "Broken"])
    #expect(content.attributes.isEmpty)
    #expect(content.missingItemRange == HCLRange(filename: "source.hcl"))
    #expect(body.partialContent(matching: HCLBodySchema()).value.remainder is HCLMockBody)
    #expect(body.missingItemRange == HCLRange(filename: "source.hcl"))
  }

  @Test func bodyWithWarningsPutsThemFirst() {
    let body = source.reporting([warningDiagnostic])

    // The schema has no `b` block, so the mock body gives an error after
    // the warning, as the native syntax does.
    let (content, diagnostics) = body.content(
      matching: HCLBodySchema(attributes: [HCLAttributeSchema(name: "a")])
    ).pair
    #expect(diagnostics.map(\.summary) == ["Odd", "Unsupported block type"])
    #expect(Array(content.attributes.keys) == ["a"])

    let (partial, partialDiagnostics) = body.partialContent(
      matching: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "b")])
    ).pair
    #expect(partialDiagnostics.map(\.summary) == ["Odd"])
    #expect(partial.content.blocks.map(\.type) == ["b"])

    // The mock body has a block, so it gives an error after the warning,
    // as the native syntax does.
    let (_, attributeDiagnostics) = body.attributesOnly().pair
    #expect(attributeDiagnostics.map(\.summary) == ["Odd", "Unexpected \"b\" block"])
  }

  @Test func bodyWithNoDiagnosticsIsTheBody() {
    #expect(source.reporting([]) is HCLMockBody)
  }

  @Test func theLastReportComesFirst() {
    // Each call wraps the body with a warning of its own.
    func warning(_ summary: String) -> HCLDiagnostics {
      [HCLDiagnostic(severity: .warning, summary: summary)]
    }
    let body = HCLMergedBody([]).reporting(warning("first")).reporting(warning("second"))
    // The outer wrapper, from the second call, gives its warning
    // first.
    #expect(body.attributesOnly().diagnostics.map(\.summary) == ["second", "first"])
  }

  @Test func deepAppliesAtEveryDepth() {
    // Three levels of nested `b` blocks, each with an attribute `a`.
    var body: any HCLBody = HCLMergedBody([])
    for _ in 0..<3 {
      body = HCLMockBody(
        HCLBodyContent(
          attributes: [String: HCLAttribute](mocking: ["a": HCLMockLiteralExpression(.true)]),
          blocks: [HCLBlock(type: "b", body: body)]))
    }
    let warn = { @Sendable (body: any HCLBody) -> any HCLBody in
      body.reporting([HCLDiagnostic(severity: .warning, summary: "w", detail: "")])
    }
    var current = body.transformingBodies(warn)
    for _ in 0..<3 {
      let (partial, diagnostics) = current.partialContent(
        matching: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "b")])
      ).pair
      let content = partial.content
      let remain = partial.remainder
      #expect(diagnostics.map(\.summary) == ["w"])
      #expect(remain.attributesOnly().value.keys.sorted() == ["a"])
      current = content.blocks[0].body
    }
    // The empty body at the bottom is transformed too.
    #expect(current.attributesOnly().diagnostics.map(\.summary) == ["w"])
  }
}
