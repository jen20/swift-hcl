import HCL

extension HCLBody {
  /// The body that the function gives for this body, where the function also
  /// changes the body of each nested block, at every depth.
  ///
  /// An extension can use it to define a block type for a body and all of the
  /// blocks in it. The function runs for a nested body when a caller gets the
  /// block from the content of the body around it.
  ///
  /// The function cannot fail, but it can give a body that gives diagnostics
  /// when a caller gets its content: see ``HCLInvalidBody`` and
  /// ``HCL/HCLBody/reporting(_:)``.
  public func transformingBodies(
    _ transform: @escaping @Sendable (any HCLBody) -> any HCLBody
  ) -> any HCLBody {
    TransformedBody(transformed: transform(self), transform: transform)
  }
}

/// A body that applies a function to the bodies of the blocks of its
/// content, when a caller gets the content.
///
/// It wraps only one level at a time: each block body is a new wrapper, so
/// the depth of the nesting uses no stack.
private struct TransformedBody: HCLBody {
  let transformed: any HCLBody
  let transform: @Sendable (any HCLBody) -> any HCLBody

  func content(matching schema: HCLBodySchema) -> HCLResult<HCLBodyContent> {
    transformed.content(matching: schema).map(transformContent)
  }

  func partialContent(matching schema: HCLBodySchema) -> HCLResult<HCLPartial<HCLBodyContent>> {
    transformed.partialContent(matching: schema).map { partial in
      HCLPartial(content: transformContent(partial.content), remainder: partial.remainder)
    }
  }

  private func transformContent(_ content: HCLBodyContent) -> HCLBodyContent {
    var content = content
    for index in content.blocks.indices {
      content.blocks[index].body = content.blocks[index].body.transformingBodies(transform)
    }
    return content
  }

  func attributesOnly() -> HCLResult<[String: HCLAttribute]> {
    // Attributes have no bodies or nested blocks.
    transformed.attributesOnly()
  }

  var missingItemRange: HCLRange {
    transformed.missingItemRange
  }
}
