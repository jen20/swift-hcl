import Cty
import HCL

/// A body whose attributes are all unknown, of an unknown type. It uses
/// another body as a template for its attributes and blocks, with their
/// source locations.
///
/// It is the body of a dynamic block whose `for_each` value is unknown.
/// A block cannot be unknown, so everything in the block is unknown.
struct UnknownBody: HCLBody {
  let template: any HCLBody
  /// The marks for the values of the attributes.
  let attributeMarks: CtyValueMarks

  var isUnknown: Bool { true }

  var valueMarks: CtyValueMarks { template.valueMarks }

  // The diagnostics of the template stay, to report where the template
  // does not match the schema.

  func content(matching schema: HCLBodySchema) -> HCLResult<HCLBodyContent> {
    template.content(matching: schema).map(fixupContent)
  }

  func partialContent(matching schema: HCLBodySchema) -> HCLResult<HCLPartial<HCLBodyContent>> {
    template.partialContent(matching: schema).map { partial in
      // The remaining content is unknown too.
      HCLPartial(
        content: fixupContent(partial.content),
        remainder: UnknownBody(template: partial.remainder, attributeMarks: attributeMarks))
    }
  }

  func attributesOnly() -> HCLResult<[String: HCLAttribute]> {
    template.attributesOnly().map(fixupAttributes)
  }

  var missingItemRange: HCLRange { template.missingItemRange }

  private func fixupContent(_ content: HCLBodyContent) -> HCLBodyContent {
    // The content leaves out the missing item range.
    HCLBodyContent(
      attributes: fixupAttributes(content.attributes),
      blocks: content.blocks.map { block in
        // Nested content is unknown too.
        var block = block
        block.body = UnknownBody(template: block.body, attributeMarks: attributeMarks)
        return block
      })
  }

  private func fixupAttributes(_ attributes: [String: HCLAttribute]) -> [String: HCLAttribute] {
    attributes.mapValues { attribute in
      var attribute = attribute
      attribute.expression = HCLConstantExpression(
        CtyValue.dynamic.withMarks(attributeMarks), range: attribute.expression.range)
      return attribute
    }
  }
}
