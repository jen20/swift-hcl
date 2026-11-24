// Decoding walks the attributes and the block types of a type in the order
// of their names, so the diagnostics come in a fixed order.
//
// A Swift type that contains a list or an optional of itself decodes
// nested blocks as deep as the input is. Decoding runs as a `Trampoline`,
// so each level costs heap memory, not system stack, and the input can be
// nested to any depth.
//
// The decoded value nests as deep as the input, and the Swift runtime
// releases a nested array or optional with recursion on the system stack.
// So decoding sets a default depth limit for a type that contains itself
// through such a field. An `HCLBlockList` releases its elements without
// recursion, so a type that contains itself only through `HCLBlockList`
// fields gets no default limit.

import Cty

extension HCLTyped {
  /// The state that every level of one decoding shares.
  struct DecodingState {
    var context: HCLEvaluationContext?
    var maximumBlockDepth: Int?
    var depth = 0
  }

  /// The value of the expression as a Swift value, or `nil` if it does not
  /// fit.
  static func decodedValue<V: Decodable>(
    _ expression: any HCLExpression, context: HCLEvaluationContext?, as type: V.Type
  ) -> HCLResult<V?> {
    var (sourceValue, diagnostics) = expression.evaluate(in: context).pair

    func unsuitable(_ error: any Error) -> HCLDiagnostic {
      HCLDiagnostic.error(
        "Unsuitable value type",
        detail: "Unsuitable value: \(error)",
        subject: expression.startRange,
        context: expression.range)
    }

    do {
      let type = try CtyType.implied(by: V.self)
      sourceValue = try sourceValue.converted(to: type)
      return HCLResult(
        try CtyValueDecoder().decode(V.self, from: sourceValue), diagnostics: diagnostics)
    } catch {
      diagnostics.append(unsuitable(error))
      return HCLResult(nil, diagnostics: diagnostics)
    }
  }

  /// Decodes the body into a new value. `block` is the block of the body,
  /// which gives the labels and the header ranges, or `nil` for a body
  /// that is not in a block.
  static func decodeBody<T: HCLDecodable>(
    _ body: any HCLBody, block: HCLBlock?, state: DecodingState
  ) -> Trampoline<HCLResult<T?>> {
    .later {
      let model = validFieldModel(for: T.self)
      let progress = Accumulation(HCLDecodedFields(model, missingItemRange: body.missingItemRange))
      return decodeAttributes(body, model, state, into: progress)
        .then { blocks in decodeBlocks(blocks, body, model, state, into: progress) }
        .map {
          if let block {
            setHeader(of: block, model, into: &progress.value)
          }
          return makeValue(
            from: progress.value, progress.diagnostics, range: body.missingItemRange)
        }
    }
  }

  /// The value that the decoded fields make, or `nil` if the diagnostics
  /// have errors or the initializer throws.
  private static func makeValue<T: HCLDecodable>(
    from fields: HCLDecodedFields<T>, _ diagnostics: HCLDiagnostics, range: HCLRange
  ) -> HCLResult<T?> {
    if diagnostics.hasErrors {
      return HCLResult(nil, diagnostics: diagnostics)
    }
    do {
      return HCLResult(try T(from: fields), diagnostics: diagnostics)
    } catch {
      var diagnostics = diagnostics + error
      if !diagnostics.hasErrors {
        // No value needs a reason, even if the initializer gives none.
        diagnostics.append(
          .error(
            "Invalid configuration",
            detail: "This configuration does not make a valid \(T.self).",
            subject: range))
      }
      return HCLResult(nil, diagnostics: diagnostics)
    }
  }

  /// Decodes the body fields and the attributes, and gives the
  /// blocks of the content.
  private static func decodeAttributes<T>(
    _ body: any HCLBody, _ model: FieldModel<T>, _ state: DecodingState,
    into progress: Accumulation<HCLDecodedFields<T>>
  ) -> Trampoline<[HCLBlock]> {
    let (fields, names) = (model.fields, model.index)
    let (schema, allowsOtherContent) = model.validSchema()

    let content: HCLBodyContent
    var remainder: any HCLBody = body
    if allowsOtherContent {
      let result = body.partialContent(matching: schema)
      content = result.value.content
      remainder = result.value.remainder
      progress.diagnostics = result.diagnostics
    } else {
      let result = body.content(matching: schema)
      content = result.value
      progress.diagnostics = result.diagnostics
    }

    let bodyFields = [(names.body, body), (names.remainingBody, remainder)].compactMap {
      index, input in
      index.map { ($0, input) }
    }
    return forEach(bodyFields) { index, input in
      guard case .body(let decode) = fields[index].action else { return .value(()) }
      return decode(input, state).map { result in
        let (value, diagnostics) = result.pair
        progress.value.values[index] = value
        progress.diagnostics.append(contentsOf: diagnostics)
      }
    }
    .map {
      for (name, index) in names.attributes.sortedByUTF8() {
        guard case .attribute(_, let decode) = fields[index].action,
          let attribute = content.attributes[name]
        else { continue }

        for (ranges, range) in [
          (names.attributeRange, attribute.range),
          (names.attributeNameRange, attribute.nameRange),
          (names.attributeValueRange, attribute.expression.range),
        ] {
          if let rangeIndex = ranges[name], case .range(let wrap) = fields[rangeIndex].action {
            progress.value.values[rangeIndex] = wrap(range)
          }
        }

        let (value, attributeDiagnostics) = decode(attribute, state.context).pair
        progress.value.values[index] = value
        progress.diagnostics.append(contentsOf: attributeDiagnostics)
      }
      return content.blocks
    }
  }

  /// Decodes the blocks.
  private static func decodeBlocks<T>(
    _ allBlocks: [HCLBlock], _ body: any HCLBody, _ model: FieldModel<T>,
    _ state: DecodingState, into progress: Accumulation<HCLDecodedFields<T>>
  ) -> Trampoline<Void> {
    let (fields, names) = (model.fields, model.index)
    let blocksByType = allBlocks.byType()

    return forEach(names.blocks.sortedByUTF8()) { typeName, index in
      guard case .block(let decoding) = fields[index].action else { return .value(()) }
      let blocks = blocksByType[typeName] ?? []

      if blocks.count > 1 && !decoding.isList {
        progress.diagnostics.append(
          .error(
            "Duplicate \(typeName) block",
            detail:
              "Only one \(typeName) block is allowed. Another was defined at \(blocks[0].definitionRange).",
            subject: blocks[1].definitionRange))
        return .value(())
      }

      if blocks.isEmpty {
        // An optional or a list keeps the value for no blocks.
        if !decoding.isOptional {
          progress.diagnostics.append(
            .error(
              "Missing \(typeName) block",
              detail: "A \(typeName) block is required.",
              subject: body.missingItemRange))
        }
        return .value(())
      }

      return decoding.decode(blocks, state).map { result in
        let (value, diagnostics) = result.pair
        progress.value.values[index] = value
        progress.diagnostics.append(contentsOf: diagnostics)
      }
    }
  }

  /// Decodes the block into a new value.
  static func decodeBlock<T: HCLDecodable>(
    _ block: HCLBlock, state: DecodingState, as type: T.Type
  ) -> Trampoline<HCLResult<T?>> {
    if let maximum = state.maximumBlockDepth, state.depth >= maximum {
      return .value(
        HCLResult(
          nil,
          diagnostics: [
            .error(
              "Block nested too deeply",
              detail: "This block is nested more than \(maximum) levels deep.",
              subject: block.definitionRange)
          ]))
    }
    var inner = state
    inner.depth += 1
    return decodeBody(block.body, block: block, state: inner)
  }

  /// Decodes each block into an element of a list. Each block decodes, so
  /// that the diagnostics have the errors of all of them. The list is
  /// `nil` if a block does not decode.
  static func decodeBlockList<V: HCLDecodable>(
    _ blocks: [HCLBlock], state: DecodingState, as type: V.Type
  ) -> Trampoline<HCLResult<[V]?>> {
    let progress = Accumulation<[V]?>([])
    return forEach(blocks) { block in
      decodeBlock(block, state: state, as: V.self).map { result in
        let (value, diagnostics) = result.pair
        progress.diagnostics.append(contentsOf: diagnostics)
        if let value {
          progress.value?.append(value)
        } else {
          progress.value = nil
        }
      }
    }
    .map { HCLResult(progress.value, diagnostics: progress.diagnostics) }
  }

  /// The computation that runs `body` for each element, in order.
  private static func forEach<S: Sequence>(
    _ elements: S, _ body: @escaping (S.Element) -> Trampoline<Void>
  ) -> Trampoline<Void> {
    let iterator = Accumulation(elements.makeIterator())
    return .loop {
      guard let element = iterator.value.next() else { return .value(false) }
      return body(element).map { true }
    }
  }

  /// Sets the label, label range, type range and definition range fields.
  private static func setHeader<T>(
    of block: HCLBlock, _ model: FieldModel<T>, into decoder: inout HCLDecodedFields<T>
  ) {
    let (fields, names) = (model.fields, model.index)
    for (labelIndex, label) in block.labels.enumerated() where labelIndex < names.labels.count {
      let (index, name) = names.labels[labelIndex]
      decoder.values[index] = label
      if let rangeIndex = names.labelRange[name], case .range(let wrap) = fields[rangeIndex].action
      {
        decoder.values[rangeIndex] = wrap(block.labelRanges[labelIndex])
      }
    }

    if let index = names.typeRange, case .range(let wrap) = fields[index].action {
      decoder.values[index] = wrap(block.typeRange)
    }

    if let index = names.definitionRange, case .range(let wrap) = fields[index].action {
      decoder.values[index] = wrap(block.definitionRange)
    }
  }

  /// Decodes a body into a body field: the body itself.
  static func bodyDecoding<V>(
    _ wrap: @escaping @Sendable (any HCLBody) -> V
  ) -> @Sendable (any HCLBody, DecodingState) -> Trampoline<HCLResult<V?>> {
    { body, _ in .value(HCLResult(wrap(body))) }
  }

  /// Decodes a body into a type.
  static func bodyDecoding<V: HCLDecodable>(
    _ type: V.Type
  ) -> @Sendable (any HCLBody, DecodingState) -> Trampoline<HCLResult<V?>> {
    { body, state in
      decodeBody(body, block: nil, state: state)
    }
  }

  /// Decodes the attributes of a body into a dictionary of Swift values.
  static func bodyDecoding<V: Decodable & SendableMetatype>(
    _ type: [String: V].Type
  ) -> @Sendable (any HCLBody, DecodingState) -> Trampoline<HCLResult<[String: V]?>> {
    attributesDecoding { attribute, context in
      decodedValue(attribute.expression, context: context, as: V.self)
    }
  }

  /// Gets the attributes of a body.
  static func bodyDecoding(
    _ type: [String: HCLAttribute].Type
  ) -> @Sendable (any HCLBody, DecodingState) -> Trampoline<HCLResult<[String: HCLAttribute]?>> {
    attributesDecoding { attribute, _ in HCLResult(attribute) }
  }

  /// Gets the expressions of the attributes of a body.
  static func bodyDecoding(
    _ type: [String: any HCLExpression].Type
  )
    -> @Sendable (any HCLBody, DecodingState) -> Trampoline<
      HCLResult<[String: any HCLExpression]?>
    >
  {
    attributesDecoding { attribute, _ in HCLResult(attribute.expression) }
  }

  /// Decodes each attribute of a body into an element. The dictionary is
  /// `nil` if the diagnostics have errors.
  private static func attributesDecoding<V>(
    _ element: @escaping @Sendable (HCLAttribute, HCLEvaluationContext?) -> HCLResult<V?>
  ) -> @Sendable (any HCLBody, DecodingState) -> Trampoline<HCLResult<[String: V]?>> {
    { body, state in
      var (attributes, diagnostics) = body.attributesOnly().pair
      var result: [String: V] = [:]
      for (name, attribute) in attributes.sortedByUTF8() {
        let (decoded, elementDiagnostics) = element(attribute, state.context).pair
        diagnostics.append(contentsOf: elementDiagnostics)
        if let decoded {
          result[name] = decoded
        }
      }
      return .value(HCLResult(diagnostics.hasErrors ? nil : result, diagnostics: diagnostics))
    }
  }
}

/// A value that the steps of one decoding build together, and the
/// diagnostics that they give.
///
/// It is a class because the deferred steps of a trampoline share it.
private final class Accumulation<Value> {
  var value: Value
  var diagnostics = HCLDiagnostics()

  init(_ value: Value) {
    self.value = value
  }
}
