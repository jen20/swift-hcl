import Cty

/// One body with the content of several bodies, in their order. With no
/// bodies, it is a body with no content.
///
/// If two of the bodies set an attribute with the same name, the methods
/// that read the content give a diagnostic.
public struct HCLMergedBody: HCLBody {
  let bodies: [any HCLBody]

  /// A body with the content of all of the bodies.
  public init(_ bodies: [any HCLBody]) {
    // A merged body in the list is unpacked, so the result is one flat
    // merged body. This also drops bodies with no content.
    self.bodies = bodies.flatMap { body in (body as? HCLMergedBody)?.bodies ?? [body] }
  }

  /// A body with the content of all of the files.
  public init(files: [HCLFile]) {
    self.init(files.map(\.body))
  }

  /// The content of all of the bodies for the schema, merged.
  ///
  /// The subject of the error for a missing required attribute is the
  /// missing item range of the first body. A caller that wants a better
  /// range can make all attributes optional and check for required ones
  /// after.
  public func content(matching schema: HCLBodySchema) -> HCLResult<HCLBodyContent> {
    mergedContent(schema) { body, schema in body.content(matching: schema) }
  }

  public func partialContent(matching schema: HCLBodySchema) -> HCLResult<
    HCLPartial<HCLBodyContent>
  > {
    var remainders: [any HCLBody] = []
    let result = mergedContent(schema) { body, schema in
      body.partialContent(matching: schema).map { partial in
        remainders.append(partial.remainder)
        return partial.content
      }
    }
    return result.map { HCLPartial(content: $0, remainder: HCLMergedBody(remainders)) }
  }

  public func attributesOnly() -> HCLResult<[String: HCLAttribute]> {
    var attributes = [String: HCLAttribute]()
    var diagnostics = HCLDiagnostics()

    for body in bodies {
      let (theseAttributes, theseDiagnostics) = body.attributesOnly().pair
      diagnostics.append(contentsOf: theseDiagnostics)

      diagnostics.append(contentsOf: merge(theseAttributes, into: &attributes))
    }

    return HCLResult(attributes, diagnostics: diagnostics)
  }

  public var missingItemRange: HCLRange {
    // With no bodies there is nothing useful, so the range is a
    // placeholder. Otherwise it is the range of the first body.
    bodies.first?.missingItemRange ?? HCLRange(filename: "<empty>")
  }

  /// Adds the attributes of one body to those of the bodies before it, and
  /// gives an error for each one that is set already.
  private func merge(
    _ new: [String: HCLAttribute], into attributes: inout [String: HCLAttribute]
  ) -> HCLDiagnostics {
    var diagnostics = HCLDiagnostics()
    // The order of the names makes the order of the diagnostics stable.
    for (name, attribute) in new.sorted(by: { $0.key < $1.key }) {
      if let existing = attributes[name] {
        diagnostics.append(
          .error(
            "Duplicate argument",
            detail: "Argument \(quoteString(name)) was already set at \(existing.nameRange)",
            subject: attribute.nameRange))
      } else {
        attributes[name] = attribute
      }
    }
    return diagnostics
  }

  /// The merge of the content that `read` gives for each body.
  private func mergedContent(
    _ schema: HCLBodySchema,
    read: (any HCLBody, HCLBodySchema) -> HCLResult<HCLBodyContent>
  ) -> HCLResult<HCLBodyContent> {
    // Any one body can set an attribute, so no attribute is required in the
    // schema for each body. The required ones are checked at the end.
    let mergedSchema = HCLBodySchema(
      attributes: schema.attributes.map { HCLAttributeSchema(name: $0.name, isRequired: false) },
      blocks: schema.blocks
    )

    var attributes: [String: HCLAttribute] = [:]
    var blocks: [HCLBlock] = []
    var diagnostics = HCLDiagnostics()

    for body in bodies {
      let (content, contentDiagnostics) = read(body, mergedSchema).pair
      diagnostics.append(contentsOf: contentDiagnostics)
      diagnostics.append(contentsOf: merge(content.attributes, into: &attributes))
      blocks.append(contentsOf: content.blocks)
    }

    // The subject of a missing attribute is the missing item range of the
    // first body, because no one body is the place it was left out of.
    diagnostics.append(
      contentsOf: SchemaMatcher.missingAttributes(schema, in: attributes, at: missingItemRange))

    return HCLResult(
      HCLBodyContent(attributes: attributes, blocks: blocks), diagnostics: diagnostics)
  }
}
