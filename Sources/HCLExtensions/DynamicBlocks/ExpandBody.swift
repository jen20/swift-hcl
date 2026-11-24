import Cty
import HCL

/// A body that wraps another body and expands its `dynamic` blocks on
/// each call to `content` or `partialContent`.
struct ExpandBody: HCLBody {
  var original: any HCLBody
  var forEachContext: HCLEvaluationContext?
  var checkForEach:
    (@Sendable (CtyValue, any HCLExpression, HCLEvaluationContext?) -> HCLDiagnostics)?
  /// The iterators of the dynamic blocks around this body.
  var scope = IteratorScope.empty
  var valueMarks = CtyValueMarks()

  // The block types that an earlier partialContent took. The original
  // body of a remaining body hides the attributes and static blocks that
  // the earlier call took, but not the dynamic blocks of those types.
  var hiddenBlocks: Set<String> = []

  func content(matching schema: HCLBodySchema) -> HCLResult<HCLBodyContent> {
    expandedContent(
      original.content(matching: extendSchema(schema)), schema: schema, partial: false)
  }

  func partialContent(matching schema: HCLBodySchema) -> HCLResult<HCLPartial<HCLBodyContent>> {
    let content = expandedContent(
      original.partialContent(matching: extendSchema(schema)).map(\.content), schema: schema,
      partial: true)

    // The remaining body wraps the remaining body of the original for the
    // schema without the `dynamic` block type, so that it keeps all of the
    // dynamic blocks. It does not keep the value marks.
    var remainder = self
    remainder.original = original.partialContent(matching: schema).value.remainder
    remainder.valueMarks = CtyValueMarks()
    remainder.hiddenBlocks.formUnion(schema.blocks.map(\.type))
    return content.map { HCLPartial(content: $0, remainder: remainder) }
  }

  /// The content of the original body with its dynamic blocks expanded.
  private func expandedContent(
    _ raw: HCLResult<HCLBodyContent>, schema: HCLBodySchema, partial: Bool
  ) -> HCLResult<HCLBodyContent> {
    let blocks = expandBlocks(schema, raw.value.blocks, partial: partial)
    return HCLResult(
      HCLBodyContent(
        attributes: prepareAttributes(raw.value.attributes), blocks: blocks.value,
        missingItemRange: original.missingItemRange),
      diagnostics: raw.diagnostics + blocks.diagnostics)
  }

  /// The schema with the `dynamic` block type, so that the dynamic blocks
  /// come in order with the other blocks.
  private func extendSchema(_ schema: HCLBodySchema) -> HCLBodySchema {
    HCLBodySchema(attributes: schema.attributes, blocks: schema.blocks + [dynamicBlockHeaderSchema])
  }

  private func prepareAttributes(_ rawAttributes: [String: HCLAttribute]) -> [String: HCLAttribute]
  {
    if scope.isEmpty && valueMarks.isEmpty {
      return rawAttributes
    }

    // Wrap the expressions so that they can use the iterator variables and
    // have the marks.
    return rawAttributes.mapValues { rawAttribute in
      var attribute = rawAttribute
      attribute.expression = ExpressionWrapper(
        expression: rawAttribute.expression, scope: scope, resultMarks: valueMarks)
      return attribute
    }
  }

  private func expandBlocks(
    _ schema: HCLBodySchema, _ rawBlocks: [HCLBlock], partial: Bool
  ) -> HCLResult<[HCLBlock]> {
    var blocks: [HCLBlock] = []
    var diagnostics = HCLDiagnostics()

    for var rawBlock in rawBlocks {
      guard rawBlock.type == "dynamic" else {
        // A static block makes no iteration, but it has the iterators
        // of this body, for its expressions and its nested dynamic blocks.
        rawBlock.body = expandChild(rawBlock.body, scope, CtyValueMarks())
        blocks.append(rawBlock)
        continue
      }

      let realBlockType = rawBlock.labels[0]
      if hiddenBlocks.contains(realBlockType) {
        continue
      }
      guard let blockSchema = schema.blocks.first(where: { $0.type == realBlockType }) else {
        // Not a block type that the caller asked for.
        if !partial {
          diagnostics.append(
            SchemaMatcher.unsupportedBlock(
              realBlockType, at: rawBlock.labelRanges[0], schema: schema))
        }
        continue
      }

      let (spec, specDiagnostics) = decodeSpec(blockSchema, rawBlock).pair
      diagnostics.append(contentsOf: specDiagnostics)
      guard let spec, !specDiagnostics.hasErrors else { continue }

      let (forEachValue, marks) = spec.forEachValue.unmarked()
      if forEachValue.isKnown {
        for (key, value) in forEachValue.elements {
          let child = scope.adding(spec.iteratorName, key: key, value: value)
          let (block, blockDiagnostics) = spec.newBlock(child, forEachContext).pair
          diagnostics.append(contentsOf: blockDiagnostics)
          if var block {
            // The new scope lets the attributes and nested blocks
            // refer to the iterator.
            block.body = expandChild(block.body, child, marks)
            blocks.append(block)
          }
        }
      } else {
        // An unknown for_each value gives one block with an unknown body,
        // so that the whole block decodes to an unknown value.
        let child = scope.adding(spec.iteratorName, key: .dynamic, value: .dynamic)
        let (block, blockDiagnostics) = spec.newBlock(child, forEachContext).pair
        diagnostics.append(contentsOf: blockDiagnostics)
        if var block {
          block.body = UnknownBody(
            template: expandChild(block.body, child, marks), attributeMarks: marks)
          blocks.append(block)
        }
      }
    }
    return HCLResult(blocks, diagnostics: diagnostics)
  }

  private func expandChild(
    _ child: any HCLBody, _ scope: IteratorScope, _ valueMarks: CtyValueMarks
  ) -> ExpandBody {
    ExpandBody(
      original: child, forEachContext: scope.evaluationContext(forEachContext),
      checkForEach: checkForEach, scope: scope, valueMarks: valueMarks)
  }

  func attributesOnly() -> HCLResult<[String: HCLAttribute]> {
    // A body that is read as attributes cannot have blocks, and this body only
    // adds blocks, so the original body answers.
    original.attributesOnly()
  }

  var missingItemRange: HCLRange { original.missingItemRange }
}
