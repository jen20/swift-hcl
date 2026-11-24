// The matching of a schema against body content that is already built,
// with the same diagnostics as the native syntax. A body that holds its
// attributes and blocks as HCLAttribute and HCLBlock values uses it, so
// that its diagnostics agree with those of a parsed body.

import Cty

/// Matches body content against a schema.
package struct SchemaMatcher {
  /// The content to match.
  package let content: HCLBodyContent

  /// A matcher for the content.
  package init(_ content: HCLBodyContent) {
    self.content = content
  }

  /// The content for the schema, with an error for each attribute or block
  /// that the schema does not name.
  package func content(matching schema: HCLBodySchema) -> HCLResult<HCLBodyContent> {
    var (partial, diagnostics) = partialContent(matching: schema).pair
    let (matched, remain) = partial

    // The attributes are sorted by name, so that the order is stable.
    for (name, attribute) in remain.attributes.sorted(by: { $0.key < $1.key }) {
      diagnostics.append(
        Self.unsupportedAttribute(
          name, at: attribute.nameRange, schema: schema, matched: matched.attributes))
    }
    for block in remain.blocks {
      diagnostics.append(Self.unsupportedBlock(block.type, at: block.typeRange, schema: schema))
    }
    return HCLResult(matched, diagnostics: diagnostics)
  }

  /// The content for the schema, and the content that the schema does not
  /// name. A block of a type that the schema names, but with the wrong
  /// number of labels, is in neither.
  package func partialContent(matching schema: HCLBodySchema) -> HCLResult<
    (content: HCLBodyContent, remainder: HCLBodyContent)
  > {
    var attributes = [String: HCLAttribute]()
    var diagnostics = HCLDiagnostics()

    for attributeSchema in schema.attributes {
      let name = attributeSchema.name
      // Compare the bytes of the names. Swift String == treats canonically
      // equivalent names as equal.
      if let attribute = content.attributes[exactKey: name] {
        attributes[name] = attribute
      }
    }
    diagnostics.append(
      contentsOf: Self.missingAttributes(schema, in: attributes, at: content.missingItemRange))

    var remainAttributes = [String: HCLAttribute]()
    for (name, attribute) in content.attributes where attributes[exactKey: name] == nil {
      remainAttributes[name] = attribute
    }

    var blocksWanted: [String: HCLBlockHeaderSchema] = [:]
    for blockSchema in schema.blocks {
      blocksWanted[blockSchema.type] = blockSchema
    }

    var blocks = [HCLBlock]()
    var remainBlocks = [HCLBlock]()
    for block in content.blocks {
      guard let blockSchema = blocksWanted[exactKey: block.type] else {
        remainBlocks.append(block)
        continue
      }
      if let labelDiagnostic = Self.labelCount(of: block, for: blockSchema) {
        diagnostics.append(labelDiagnostic)
        continue
      }
      blocks.append(block)
    }

    return HCLResult(
      (
        content: HCLBodyContent(
          attributes: attributes, blocks: blocks, missingItemRange: content.missingItemRange),
        remainder: HCLBodyContent(
          attributes: remainAttributes, blocks: remainBlocks,
          missingItemRange: content.missingItemRange)
      ), diagnostics: diagnostics)
  }

  /// The attributes of the content, with an error for its first block.
  /// The attributes come back in spite of the error, so that some analysis
  /// can go on.
  package func attributesOnly() -> HCLResult<[String: HCLAttribute]> {
    let diagnostics: HCLDiagnostics = content.blocks.first.map { [Self.unexpectedBlock($0)] } ?? []
    return HCLResult(content.attributes, diagnostics: diagnostics)
  }

  /// The error for a block in a body that can only have attributes.
  package static func unexpectedBlock(_ block: HCLBlock) -> HCLDiagnostic {
    HCLDiagnostic.error(
      "Unexpected \(quoteString(block.type)) block",
      detail: "Blocks are not allowed here.",
      subject: block.typeRange)
  }

  /// An error for each required attribute of the schema that the
  /// attributes do not have, in the order of the schema.
  package static func missingAttributes(
    _ schema: HCLBodySchema, in attributes: [String: HCLAttribute], at range: HCLRange
  ) -> HCLDiagnostics {
    var diagnostics = HCLDiagnostics()
    for attributeSchema in schema.attributes
    where attributeSchema.isRequired && attributes[exactKey: attributeSchema.name] == nil {
      diagnostics.append(missingAttribute(attributeSchema.name, at: range))
    }
    return diagnostics
  }

  /// The error for a required attribute that is not set.
  package static func missingAttribute(_ name: String, at range: HCLRange) -> HCLDiagnostic {
    HCLDiagnostic.error(
      "Missing required argument",
      detail: "The argument \(quoteString(name)) is required, but no definition was found.",
      subject: range)
  }

  /// The error for an attribute that the schema does not name, with a
  /// suggestion of a close name that the matched attributes do not have.
  package static func unsupportedAttribute(
    _ name: String, at range: HCLRange, schema: HCLBodySchema, matched: [String: HCLAttribute]
  ) -> HCLDiagnostic {
    let suggestions = schema.attributes.map(\.name).filter { matched[$0] == nil }
    var suggestion = didYouMean(name, in: suggestions)
    if suggestion == nil, schema.blocks.contains(where: { $0.type == name }) {
      suggestion = " Did you mean to define a block of type \(quoteString(name))?"
    }
    return .error(
      "Unsupported argument",
      detail: "An argument named \(quoteString(name)) is not expected here.\(suggestion ?? "")",
      subject: range)
  }

  /// The error for a block of a type that the schema does not name.
  package static func unsupportedBlock(
    _ type: String, at range: HCLRange, schema: HCLBodySchema
  ) -> HCLDiagnostic {
    var suggestion = didYouMean(type, in: schema.blocks.map(\.type))
    if suggestion == nil, schema.attributes.contains(where: { $0.name == type }) {
      suggestion =
        " Did you mean to define argument \(quoteString(type))? If so, use the equals sign to assign it a value."
    }
    return .error(
      "Unsupported block type",
      detail: "Blocks of type \(quoteString(type)) are not expected here.\(suggestion ?? "")",
      subject: range)
  }

  /// The error for a block with more or fewer labels than the schema
  /// names, or `nil` if the number is right.
  ///
  /// An extra label is the subject of the error, and a missing one points
  /// at the opening brace. A block with no range for its extra label
  /// points at its definition range.
  package static func labelCount(
    of block: HCLBlock, for schema: HCLBlockHeaderSchema
  ) -> HCLDiagnostic? {
    let name = block.type
    let labelNames = schema.labelNames
    let context = block.typeRange.extended(to: block.openBraceRange)

    if block.labels.count > labelNames.count {
      let subject =
        block.labelRanges.indices.contains(labelNames.count)
        ? block.labelRanges[labelNames.count] : block.definitionRange
      let detail =
        labelNames.isEmpty
        ? "No labels are expected for \(name) blocks."
        : "Only \(labelNames.count) labels (\(labelNames.joined(separator: ", "))) are expected for \(name) blocks."
      return .error(
        "Extraneous label for \(name)", detail: detail,
        subject: subject, context: context)
    }

    if block.labels.count < labelNames.count {
      return .error(
        "Missing \(labelNames[block.labels.count]) for \(name)",
        detail:
          "All \(name) blocks must have \(labelNames.count) labels (\(labelNames.joined(separator: ", "))).",
        subject: block.openBraceRange, context: context)
    }

    return nil
  }
}
