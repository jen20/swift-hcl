// The attributes of a body are a dictionary, and its blocks are an array.
// They are not nodes.

import Cty

extension HCLSyntax {
  /// The body of a file or a block in the native syntax.
  public final class Body: Node, HCLBody, Sendable {
    /// The attributes, by name.
    public var attributes: [String: Attribute] { attributesSlot.value }

    private let attributesSlot: ReleaseSlot<[String: Attribute]>

    /// The blocks, in source order.
    public var blocks: [Block] { blocksSlot.value }

    private let blocksSlot: ReleaseSlot<[Block]>

    // The names that a partial content took, in the remaining body of
    // partialContent(_:). Both are empty in a body from the parser.
    let hiddenAttributes: Set<String>
    let hiddenBlocks: Set<String>

    /// The source range of the body.
    public let range: HCLRange

    /// The empty range at the end of the last token of the body.
    public let endRange: HCLRange

    /// Creates a syntax body.
    public init(
      attributes: [String: Attribute] = [:], blocks: [Block] = [], range: HCLRange = .unknown,
      endRange: HCLRange = .unknown
    ) {
      self.attributesSlot = ReleaseSlot(attributes)
      self.blocksSlot = ReleaseSlot(blocks)
      self.range = range
      self.endRange = endRange
      self.hiddenAttributes = []
      self.hiddenBlocks = []
    }

    /// A body that hides the names that a partial content took.
    init(
      attributes: [String: Attribute], blocks: [Block], range: HCLRange, endRange: HCLRange,
      hiddenAttributes: Set<String>, hiddenBlocks: Set<String>
    ) {
      self.attributesSlot = ReleaseSlot(attributes)
      self.blocksSlot = ReleaseSlot(blocks)
      self.range = range
      self.endRange = endRange
      self.hiddenAttributes = hiddenAttributes
      self.hiddenBlocks = hiddenBlocks
    }

    /// The child nodes, in order.
    public var children: [any Node] {
      // The attributes are sorted, so that the order is stable.
      attributes.sorted { $0.key < $1.key }.map(\.value) + blocks
    }

    /// The content of the body for the schema, with an error for each
    /// attribute or block that the schema does not name.
    public func content(matching schema: HCLBodySchema) -> HCLResult<HCLBodyContent> {
      var (content, hidden, diagnostics) = matchedContent(schema)

      // The attributes are sorted by name, so that the order is stable.
      for (name, attribute) in attributes.sorted(by: { $0.key < $1.key })
      where !hidden.attributes.contains(exactString: name) {
        diagnostics.append(
          SchemaMatcher.unsupportedAttribute(
            name, at: attribute.nameRange, schema: schema, matched: content.attributes))
      }

      for block in blocks where !hidden.blocks.contains(exactString: block.type) {
        diagnostics.append(
          SchemaMatcher.unsupportedBlock(block.type, at: block.typeRange, schema: schema))
      }

      return HCLResult(content, diagnostics: diagnostics)
    }

    /// The content of the body for the schema. The remaining body has the
    /// attributes and blocks that the schema does not name.
    public func partialContent(matching schema: HCLBodySchema) -> HCLResult<
      HCLPartial<HCLBodyContent>
    > {
      let (content, hidden, diagnostics) = matchedContent(schema)
      let remainder = Body(
        attributes: attributes, blocks: blocks, range: range, endRange: endRange,
        hiddenAttributes: hidden.attributes, hiddenBlocks: hidden.blocks)
      return HCLResult(
        HCLPartial(content: content, remainder: remainder), diagnostics: diagnostics)
    }

    /// The content of the body for the schema, and the names that are hidden
    /// after this read: those that were hidden before and those of the
    /// schema.
    private func matchedContent(_ schema: HCLBodySchema) -> (
      content: HCLBodyContent, hidden: (attributes: Set<String>, blocks: Set<String>),
      diagnostics: HCLDiagnostics
    ) {
      var attributes = [String: HCLAttribute]()
      var blocks = [HCLBlock]()
      var diagnostics = HCLDiagnostics()
      var hiddenAttributes = self.hiddenAttributes
      var hiddenBlocks = self.hiddenBlocks

      for attributeSchema in schema.attributes {
        let name = attributeSchema.name
        // Compare the bytes of the names. Swift String == treats canonically
        // equivalent names as equal.
        guard let attribute = self.attributes[exactKey: name], !hiddenAttributes.contains(name)
        else {
          if attributeSchema.isRequired {
            diagnostics.append(SchemaMatcher.missingAttribute(name, at: missingItemRange))
          }
          continue
        }
        hiddenAttributes.insert(name)
        attributes[name] = HCLAttribute(attribute)
      }

      var blocksWanted: [String: HCLBlockHeaderSchema] = [:]
      for blockSchema in schema.blocks {
        blocksWanted[blockSchema.type] = blockSchema
      }

      for block in self.blocks {
        if hiddenBlocks.contains(exactString: block.type) {
          continue
        }
        guard let blockSchema = blocksWanted[exactKey: block.type] else {
          continue
        }
        let hclBlock = HCLBlock(block)
        if let labelDiagnostic = SchemaMatcher.labelCount(of: hclBlock, for: blockSchema) {
          diagnostics.append(labelDiagnostic)
          continue
        }
        blocks.append(hclBlock)
      }

      // The blocks are hidden only after all of them are processed, so
      // that more than one block of a type can be processed.
      for blockSchema in schema.blocks {
        hiddenBlocks.insert(blockSchema.type)
      }

      let content = HCLBodyContent(
        attributes: attributes, blocks: blocks, missingItemRange: missingItemRange)
      return (content, (hiddenAttributes, hiddenBlocks), diagnostics)
    }

    /// The attributes of the body, with an error for the first block.
    public func attributesOnly() -> HCLResult<[String: HCLAttribute]> {
      var attributes = [String: HCLAttribute]()
      var diagnostics = HCLDiagnostics()

      if let example = blocks.first(where: { !hiddenBlocks.contains($0.type) }) {
        diagnostics.append(SchemaMatcher.unexpectedBlock(HCLBlock(example)))
        // The attributes still come back, so that some analysis can go on
        // in spite of the error.
      }

      for (name, attribute) in self.attributes
      where !hiddenAttributes.contains(exactString: name) {
        attributes[name] = HCLAttribute(attribute)
      }

      return HCLResult(attributes, diagnostics: diagnostics)
    }

    /// The empty range at the start of the body.
    public var missingItemRange: HCLRange {
      HCLRange(filename: range.filename, start: range.start, end: range.start)
    }
  }

  /// An attribute definition in a body: a name and an expression.
  public final class Attribute: Node, Sendable {
    /// The attribute name.
    public let name: String

    /// The expression of the attribute.
    public var expression: any Expression { expressionSlot.value }

    private let expressionSlot: ReleaseSlot<any Expression>

    /// The range of the whole definition.
    public let range: HCLRange

    /// The range of the attribute name.
    public let nameRange: HCLRange

    /// The range of the equals sign.
    public let equalsRange: HCLRange

    /// Creates a syntax attribute.
    public init(
      name: String, expression: any Expression, range: HCLRange = .unknown,
      nameRange: HCLRange = .unknown, equalsRange: HCLRange = .unknown
    ) {
      self.name = name
      self.expressionSlot = ReleaseSlot(expression)
      self.range = range
      self.nameRange = nameRange
      self.equalsRange = equalsRange
    }

    /// The child nodes, in order.
    public var children: [any Node] { [expression] }
  }

  /// A nested block: a type, labels and a body.
  public final class Block: Node, Sendable {
    /// The block type name.
    public let type: String

    /// The labels.
    public let labels: [String]

    /// The body of the block.
    public var body: Body { bodySlot.value }

    private let bodySlot: ReleaseSlot<Body>

    /// The range of the block type name.
    public let typeRange: HCLRange

    /// The range of each label.
    public let labelRanges: [HCLRange]

    /// The range of the opening brace.
    public let openBraceRange: HCLRange

    /// The range of the closing brace.
    public let closeBraceRange: HCLRange

    /// Creates a syntax block.
    public init(
      type: String, labels: [String] = [], body: Body, typeRange: HCLRange = .unknown,
      labelRanges: [HCLRange] = [], openBraceRange: HCLRange = .unknown,
      closeBraceRange: HCLRange = .unknown
    ) {
      self.type = type
      self.labels = labels
      self.bodySlot = ReleaseSlot(body)
      self.typeRange = typeRange
      self.labelRanges = labelRanges
      self.openBraceRange = openBraceRange
      self.closeBraceRange = closeBraceRange
    }

    /// The child nodes, in order.
    public var children: [any Node] { [body] }

    /// The range from the type name to the closing brace.
    public var range: HCLRange {
      typeRange.extended(to: closeBraceRange)
    }

    /// The range of the block header, from the type name to the last label.
    public var definitionRange: HCLRange {
      typeRange.extended(to: labelRanges.last ?? typeRange)
    }
  }
}

extension HCLAttribute {
  /// The attribute of a syntax tree as an attribute of any syntax.
  public init(_ attribute: HCLSyntax.Attribute) {
    self.init(
      name: attribute.name, expression: attribute.expression, range: attribute.range,
      nameRange: attribute.nameRange)
  }
}

extension HCLBlock {
  /// The block of a syntax tree as a block of any syntax.
  public init(_ block: HCLSyntax.Block) {
    self.init(
      type: block.type, labels: block.labels, body: block.body,
      definitionRange: block.definitionRange, typeRange: block.typeRange,
      labelRanges: block.labelRanges, openBraceRange: block.openBraceRange)
  }
}
