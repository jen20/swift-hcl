import Cty

// The specs of nested blocks.

/// The first block of the type in the content.
private func firstBlock(_ content: HCLBodyContent, ofType typeName: String) -> HCLBlock? {
  content.blocks.first { $0.type == typeName }
}

/// The variables that the nested spec needs for each block of the type.
private func nestedVariables(
  _ content: HCLBodyContent, _ typeName: String, _ nested: HCLSpec
) -> [HCLTraversal] {
  content.blocks.filter { $0.type == typeName }.flatMap {
    nested.variables(in: $0.body)
  }
}

/// The range of the value of the first block of the type.
private func firstBlockSourceRange(
  _ content: HCLBodyContent, _ typeName: String, _ nested: HCLSpec
) -> HCLRange {
  guard let block = firstBlock(content, ofType: typeName) else {
    return content.missingItemRange
  }
  return nested.sourceRange(in: block.body, BlockLabel.labels(of: block))
}

/// A spec whose value is the value of the body of one nested block of a
/// type, with a nested spec.
///
/// If the block is missing, the value is null, and if the block is
/// required, there is also an error diagnostic.
struct BlockSpec {
  let typeName: String
  let nested: HCLSpec
  let isRequired: Bool
}

/// A spec whose value is a list of the values of the bodies of all the
/// nested blocks of a type, with a nested spec.
struct BlockListSpec {
  let typeName: String
  let nested: HCLSpec
  let count: BlockCount
}

/// A spec whose value is a tuple of the values of the bodies of all the
/// nested blocks of a type, with a nested spec.
///
/// Unlike ``BlockListSpec``, the blocks can have values of different
/// types, where the nested spec has the dynamic type.
struct BlockTupleSpec {
  let typeName: String
  let nested: HCLSpec
  let count: BlockCount
}

/// A spec whose value is a set of the values of the bodies of all the
/// nested blocks of a type, with a nested spec.
struct BlockSetSpec {
  let typeName: String
  let nested: HCLSpec
  let count: BlockCount
}

/// A spec whose value is a map of the values of the bodies of all the
/// nested blocks of a type, with a nested spec.
///
/// Each label name gives one level of maps, keyed by that label of the
/// blocks. There must be at least one label name. The nested spec must
/// not have the dynamic type.
struct BlockMapSpec {
  let typeName: String
  let labelNames: [String]
  let nested: HCLSpec
}

/// A spec whose value is an object of the values of the bodies of all
/// the nested blocks of a type, with a nested spec.
///
/// Each label name gives one level of objects, with the labels of the
/// blocks as attribute names. There must be at least one label name.
/// Unlike ``BlockMapSpec``, the blocks can have values of different
/// types.
struct BlockObjectSpec {
  let typeName: String
  let labelNames: [String]
  let nested: HCLSpec
}

/// A spec whose value is a map of the attributes of one nested block of
/// a type, each converted to an element type.
///
/// There must be at most one block of the type, with no labels and only
/// attributes. It is an alternative to an ``AttributeSpec`` of a map type,
/// where block syntax is wanted.
struct BlockAttributesSpec {
  let typeName: String
  let elementType: CtyType
  let isRequired: Bool
}

/// A spec whose value is a label of the block whose body is decoded.
///
/// Use it only in the nested spec of a block spec: elsewhere it stops the
/// program. The label specs of one block must have consecutive indexes
/// from zero. The greatest index sets the number of labels that the
/// blocks must have.
struct BlockLabelSpec {
  let index: Int
  let name: String
}

extension BlockSpec: SpecImplementation {
  func blockHeaderSchemata() -> [HCLBlockHeaderSchema] {
    [HCLBlockHeaderSchema(type: typeName, labelNames: labelSpecNames(nested))]
  }

  var blockContentSpec: HCLSpec? { nested }

  func variablesNeeded(_ content: HCLBodyContent) -> [HCLTraversal] {
    guard let block = firstBlock(content, ofType: typeName) else { return [] }
    return nested.variables(in: block.body)
  }

  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    var diagnostics = HCLDiagnostics()
    var childBlock: HCLBlock?
    for candidate in content.blocks where candidate.type == typeName {
      if let childBlock {
        diagnostics.append(
          .error(
            "Duplicate \(typeName) block",
            detail:
              "Only one block of type \(quoteString(typeName)) is allowed. Previous definition was at \(childBlock.definitionRange).",
            subject: candidate.definitionRange))
        break
      }
      childBlock = candidate
    }

    guard let childBlock else {
      if isRequired {
        diagnostics.append(
          .error(
            "Missing \(typeName) block",
            detail: "A block of type \(quoteString(typeName)) is required here.",
            subject: content.missingItemRange))
      }
      let type = nested.implementation.impliedType()
      return HCLResult(.null(type.withoutOptionalAttributes()), diagnostics: diagnostics)
    }

    let (value, childDiagnostics) = nested.decode(
      childBlock.body, BlockLabel.labels(of: childBlock), context
    ).pair
    diagnostics.append(contentsOf: childDiagnostics)
    return HCLResult(value, diagnostics: diagnostics)
  }

  func impliedType() -> CtyType {
    nested.implementation.impliedType()
  }

  func sourceRange(_ content: HCLBodyContent, _ blockLabels: [BlockLabel]) -> HCLRange {
    firstBlockSourceRange(content, typeName, nested)
  }
}

/// The parts that ``BlockListSpec``, ``BlockTupleSpec`` and
/// ``BlockSetSpec`` share.
private protocol BlockSequenceSpec: SpecImplementation {
  var typeName: String { get }
  var nested: HCLSpec { get }
  var count: BlockCount { get }
}

extension BlockSequenceSpec {
  func blockHeaderSchemata() -> [HCLBlockHeaderSchema] {
    [HCLBlockHeaderSchema(type: typeName, labelNames: labelSpecNames(nested))]
  }

  var blockContentSpec: HCLSpec? { nested }

  func variablesNeeded(_ content: HCLBodyContent) -> [HCLTraversal] {
    nestedVariables(content, typeName, nested)
  }

  func sourceRange(_ content: HCLBodyContent, _ blockLabels: [BlockLabel]) -> HCLRange {
    // The range of the first block, as the blocks need not be next to
    // each other.
    firstBlockSourceRange(content, typeName, nested)
  }

  /// The values of the blocks, each with its source range, and the
  /// diagnostics with those of the number of blocks. The values are `nil`
  /// if a body is wholly unknown.
  func decodeBlocks(
    _ content: HCLBodyContent, _ context: HCLEvaluationContext?
  ) -> HCLResult<[(value: CtyValue, range: HCLRange)]?> {
    var diagnostics = HCLDiagnostics()
    var elements: [(value: CtyValue, range: HCLRange)] = []
    for childBlock in content.blocks where childBlock.type == typeName {
      let labels = BlockLabel.labels(of: childBlock)
      let (value, childDiagnostics) = nested.decode(childBlock.body, labels, context).pair
      diagnostics.append(contentsOf: childDiagnostics)
      if childBlock.body.isUnknown {
        // An unknown body makes the whole value unknown.
        return HCLResult(nil, diagnostics: diagnostics)
      }
      elements.append(
        (
          value.withMarks(childBlock.body.valueMarks),
          nested.sourceRange(in: childBlock.body, labels)
        ))
    }

    if elements.count < count.minimum {
      diagnostics.append(
        .error(
          "Insufficient \(typeName) blocks",
          detail: "At least \(count.minimum) \(quoteString(typeName)) blocks are required.",
          subject: content.missingItemRange))
    } else if let maximum = count.maximum, elements.count > maximum {
      diagnostics.append(
        .error(
          "Too many \(typeName) blocks",
          detail: "No more than \(maximum) \(quoteString(typeName)) blocks are allowed",
          subject: elements[maximum].range))
    }
    return HCLResult(elements, diagnostics: diagnostics)
  }

  /// The collection that `make` builds from the values converted to one
  /// element type, or `nil` with a diagnostic if they have no common type.
  func unifyElements(
    _ elements: [(value: CtyValue, range: HCLRange)], _ diagnostics: inout HCLDiagnostics,
    make: ([CtyValue]) throws(CtyError) -> CtyValue
  ) -> CtyValue? {
    // A list or set needs one element type. The values can have different
    // types where the nested spec has the dynamic type, so they must
    // all convert to one type.
    guard
      let (_, conversions) = CtyType.unified(elements.map(\.value.type), allowing: .valueDependent)
    else {
      diagnostics.append(
        .error(
          "Unconsistent argument types in \(typeName) blocks",
          detail: "Corresponding attributes in all blocks of this type must be the same.",
          subject: elements[0].range))
      return nil
    }
    var values: [CtyValue] = []
    for (index, element) in elements.enumerated() {
      guard let conversion = conversions[index] else {
        values.append(element.value)
        continue
      }
      do {
        values.append(try conversion(element.value))
      } catch {
        diagnostics.append(
          .error(
            "Unconsistent argument types in \(typeName) blocks",
            detail: "Block with index \(index) has inconsistent argument types: \(error).",
            subject: element.range))
        return nil
      }
    }
    do {
      return try make(values)
    } catch {
      diagnostics.append(
        .error(
          "Unconsistent argument types in \(typeName) blocks",
          detail: "Corresponding attributes in all blocks of this type must be the same: \(error).",
          subject: elements[0].range))
      return nil
    }
  }
}

extension BlockListSpec: BlockSequenceSpec {
  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    var (elements, diagnostics) = decodeBlocks(content, context).pair
    guard let elements else {
      return HCLResult(
        .unknown(impliedType().withoutOptionalAttributes()), diagnostics: diagnostics)
    }
    if elements.isEmpty {
      return HCLResult(
        .emptyList(of: nested.implementation.impliedType()), diagnostics: diagnostics
      )
    }
    guard let value = unifyElements(elements, &diagnostics, make: CtyValue.list) else {
      return HCLResult(.dynamic, diagnostics: diagnostics)
    }
    return HCLResult(value, diagnostics: diagnostics)
  }

  func impliedType() -> CtyType {
    .list(nested.implementation.impliedType())
  }
}

extension BlockTupleSpec: BlockSequenceSpec {
  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    let (elements, diagnostics) = decodeBlocks(content, context).pair
    guard let elements else {
      return HCLResult(
        .unknown(impliedType().withoutOptionalAttributes()), diagnostics: diagnostics)
    }
    return HCLResult(.tuple(elements.map(\.value)), diagnostics: diagnostics)
  }

  func impliedType() -> CtyType {
    // The number of blocks is not known before the decode.
    .dynamic
  }
}

extension BlockSetSpec: BlockSequenceSpec {
  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    var (elements, diagnostics) = decodeBlocks(content, context).pair
    guard let elements else {
      return HCLResult(
        .unknown(impliedType().withoutOptionalAttributes()), diagnostics: diagnostics)
    }
    if elements.isEmpty {
      return HCLResult(
        .emptySet(of: nested.implementation.impliedType()), diagnostics: diagnostics)
    }
    guard let value = unifyElements(elements, &diagnostics, make: CtyValue.set) else {
      return HCLResult(.dynamic, diagnostics: diagnostics)
    }
    return HCLResult(value, diagnostics: diagnostics)
  }

  func impliedType() -> CtyType {
    .set(nested.implementation.impliedType())
  }
}

/// The parts that ``BlockMapSpec`` and ``BlockObjectSpec``
/// share.
private protocol BlockKeyedSpec: SpecImplementation {
  var typeName: String { get }
  var labelNames: [String] { get }
  var nested: HCLSpec { get }
}

extension BlockKeyedSpec {
  func blockHeaderSchemata() -> [HCLBlockHeaderSchema] {
    [HCLBlockHeaderSchema(type: typeName, labelNames: labelNames + labelSpecNames(nested))]
  }

  var blockContentSpec: HCLSpec? { nested }

  func variablesNeeded(_ content: HCLBodyContent) -> [HCLTraversal] {
    nestedVariables(content, typeName, nested)
  }

  func sourceRange(_ content: HCLBodyContent, _ blockLabels: [BlockLabel]) -> HCLRange {
    firstBlockSourceRange(content, typeName, nested)
  }

  /// The value of the blocks, keyed by their labels: `nil` if there are
  /// no blocks, and ``CtyValue/unknown(_:)`` of the implied type if a body
  /// is wholly unknown. `make` builds one level of the value from its
  /// elements. If it throws, the value is unknown, with a diagnostic.
  func decodeBlocks(
    _ content: HCLBodyContent, _ context: HCLEvaluationContext?,
    make: ([String: CtyValue]) throws(CtyError) -> CtyValue
  ) -> HCLResult<CtyValue?> {
    var diagnostics = HCLDiagnostics()
    // The leaves are all at the same depth, so a dictionary keyed by the key
    // labels gives the same result as nested maps.
    var elements: [[String]: CtyValue] = [:]
    for childBlock in content.blocks where childBlock.type == typeName {
      if childBlock.body.isUnknown {
        // An unknown body makes the whole value unknown.
        return HCLResult(
          .unknown(impliedType().withoutOptionalAttributes()), diagnostics: diagnostics)
      }

      let childLabels = BlockLabel.labels(of: childBlock)
      let (value, childDiagnostics) = nested.decode(
        childBlock.body, Array(childLabels[labelNames.count...]), context
      ).pair
      diagnostics.append(contentsOf: childDiagnostics)

      let key = Array(childBlock.labels[..<labelNames.count])
      if elements[key] != nil {
        let labels = childBlock.labels.map { " " + quoteString($0) }.joined()
        diagnostics.append(
          .error(
            "Duplicate \(typeName) block",
            detail:
              "A block for \(typeName)\(labels) was already defined. The \(typeName) labels must be unique.",
            subject: childBlock.definitionRange))
        continue
      }
      elements[key] = value.withMarks(childBlock.body.valueMarks)
    }

    if elements.isEmpty {
      return HCLResult(nil, diagnostics: diagnostics)
    }

    // Build the levels from the innermost out.
    var level = elements
    for _ in labelNames {
      var outer: [[String]: [String: CtyValue]] = [:]
      for (key, value) in level {
        outer[Array(key.dropLast()), default: [:]][key[key.count - 1]] = value
      }
      do {
        level = try outer.mapValues { elements throws(CtyError) in try make(elements) }
      } catch {
        let first = content.blocks.first { $0.type == typeName }!
        diagnostics.append(
          .error(
            "Unconsistent argument types in \(typeName) blocks",
            detail:
              "Corresponding attributes in all blocks of this type must be the same: \(error).",
            subject: first.definitionRange))
        return HCLResult(
          .unknown(impliedType().withoutOptionalAttributes()), diagnostics: diagnostics)
      }
    }
    return HCLResult(level[[]], diagnostics: diagnostics)
  }
}

extension BlockMapSpec: BlockKeyedSpec {
  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    precondition(
      !impliedType().hasDynamicTypes,
      "the content of a block map allows any type, so the map has no element type")
    let (value, diagnostics) = decodeBlocks(content, context, make: CtyValue.map).pair
    if let value { return HCLResult(value, diagnostics: diagnostics) }
    return HCLResult(
      .emptyMap(of: nested.implementation.impliedType()), diagnostics: diagnostics)
  }

  func impliedType() -> CtyType {
    var type = nested.implementation.impliedType()
    for _ in labelNames {
      type = .map(type)
    }
    return type
  }
}

extension BlockObjectSpec: BlockKeyedSpec {
  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    // CtyValue.object does not throw. On WASM, a call to it as a function
    // that throws a CtyError traps, so it needs a closure of that type.
    let (value, diagnostics) = decodeBlocks(content, context) { elements throws(CtyError) in
      CtyValue.object(elements)
    }.pair
    if let value { return HCLResult(value, diagnostics: diagnostics) }
    return HCLResult(.emptyObject, diagnostics: diagnostics)
  }

  func impliedType() -> CtyType {
    // The labels of the blocks are not known before the decode.
    .dynamic
  }
}

extension BlockAttributesSpec: SpecImplementation {
  func blockHeaderSchemata() -> [HCLBlockHeaderSchema] {
    [HCLBlockHeaderSchema(type: typeName)]
  }

  var blockContentSpec: HCLSpec? {
    // The body is read as attributes, not with a spec, but a spec marks the
    // block as one that this spec declares.
    [:]
  }

  func variablesNeeded(_ content: HCLBodyContent) -> [HCLTraversal] {
    guard let block = findBlock(content).block else { return [] }
    let (attributes, diagnostics) = block.body.attributesOnly().pair
    if diagnostics.hasErrors { return [] }
    // In source order, so that the errors that follow are in source order
    // too.
    return attributes.values.flatMap(\.expression.variables).sorted {
      $0.sourceRange.start.byte < $1.sourceRange.start.byte
    }
  }

  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    var diagnostics = HCLDiagnostics()
    let (block, other) = findBlock(content)
    guard let block else {
      if isRequired {
        diagnostics.append(
          .error(
            "Missing \(typeName) block",
            detail: "A block of type \(quoteString(typeName)) is required here.",
            subject: content.missingItemRange))
      }
      return HCLResult(
        .null(CtyType.map(elementType).withoutOptionalAttributes()), diagnostics: diagnostics)
    }
    if let other {
      diagnostics.append(
        .error(
          "Duplicate \(typeName) block",
          detail:
            "Only one block of type \(quoteString(typeName)) is allowed. Previous definition was at \(block.definitionRange).",
          subject: other.definitionRange))
    }

    let (attributes, attributeDiagnostics) = block.body.attributesOnly().pair
    diagnostics.append(contentsOf: attributeDiagnostics)
    if attributes.isEmpty {
      return HCLResult(.emptyMap(of: elementType), diagnostics: diagnostics)
    }

    let decoder = HCLCustomDecode.decoder(for: elementType)
    var values: [String: CtyValue] = [:]
    // The attributes are in source order, so that the order is stable.
    let sorted = attributes.values.sorted { $0.range.start.byte < $1.range.start.byte }
    for attribute in sorted {
      if let decoder {
        let (value, decodeDiagnostics) = decoder(attribute.expression, context).pair
        diagnostics.append(contentsOf: decodeDiagnostics)
        values[attribute.name] = value ?? .unknown(elementType)
        continue
      }

      var (value, valueDiagnostics) = attribute.expression.evaluate(in: context).pair
      diagnostics.append(contentsOf: valueDiagnostics)
      do {
        value = try value.converted(to: elementType)
      } catch {
        let expressionRange = attribute.expression.range
        diagnostics.append(
          .error(
            "Invalid attribute value",
            detail: "Invalid value for attribute of \(quoteString(typeName)) block: \(error).",
            subject: expressionRange,
            context: attribute.nameRange.extended(to: expressionRange),
            expression: attribute.expression, evaluationContext: context))
        value = .unknown(elementType)
      }
      values[attribute.name] = value
    }
    // A custom decoder can give a value of another type than its own,
    // which the map cannot hold with the others.
    do {
      return HCLResult(try .map(values), diagnostics: diagnostics)
    } catch {
      diagnostics.append(
        .error(
          "Invalid attribute values",
          detail:
            "The attributes of \(quoteString(typeName)) block have inconsistent types: \(error).",
          subject: block.definitionRange))
      return HCLResult(.unknown(.map(elementType)), diagnostics: diagnostics)
    }
  }

  func impliedType() -> CtyType { .map(elementType) }

  func sourceRange(_ content: HCLBodyContent, _ blockLabels: [BlockLabel]) -> HCLRange {
    findBlock(content).block?.definitionRange ?? content.missingItemRange
  }

  /// The first block of the type, and the second one if there is one.
  private func findBlock(_ content: HCLBodyContent) -> (block: HCLBlock?, other: HCLBlock?) {
    var block: HCLBlock?
    for candidate in content.blocks where candidate.type == typeName {
      if let block { return (block, candidate) }
      block = candidate
    }
    return (block, nil)
  }
}

extension BlockLabelSpec: SpecImplementation {
  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel],
    _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    precondition(index < blockLabels.count, "a label spec is not part of the content of a block")
    return HCLResult(.string(blockLabels[index].value))
  }

  func impliedType() -> CtyType {
    // A label is always a string.
    .string
  }

  func sourceRange(_ content: HCLBodyContent, _ blockLabels: [BlockLabel]) -> HCLRange {
    precondition(index < blockLabels.count, "a label spec is not part of the content of a block")
    return blockLabels[index].range
  }
}

/// The names of the labels that the label specs in the spec give, in
/// index order.
private func labelSpecNames(_ spec: HCLSpec) -> [String] {
  var names: [Int: String] = [:]
  spec.visitSameBody { spec in
    if let labelSpec = spec.implementation as? BlockLabelSpec {
      names[labelSpec.index] = labelSpec.name
    }
  }
  guard let maxIndex = names.keys.max() else { return [] }
  return (0...maxIndex).map { index in
    // A missing name means that the indexes are not consecutive, which a
    // valid spec does not allow.
    if let name = names[index], !name.isEmpty { return name }
    return index < 10 ? "missing0\(index)" : "missing\(index)"
  }
}
