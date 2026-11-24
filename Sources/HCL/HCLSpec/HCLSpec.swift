import Cty

/// A description of how to decode a body into one value.
///
/// A spec is a tree. The spec at the top is usually an object, which a
/// dictionary literal makes:
///
/// ```swift
/// let spec: HCLSpec = [
///   "name": .attribute("name", as: .string, isRequired: true),
///   "port": .attribute("port", as: .number).defaulting(to: .constant(8080)),
///   "rules": .blockList("rule", count: 1..., content: [
///     "action": .label(0, named: "action"),
///     "cidr": .attribute("cidr", as: .string),
///   ]),
/// ]
/// let value = try spec.decode(file.body).get()
/// ```
///
/// ``variables(in:)`` gives the variables that a decode needs, so that a
/// caller can build its evaluation context.
public struct HCLSpec: Sendable {
  let implementation: any SpecImplementation

  private init(_ implementation: any SpecImplementation) {
    self.implementation = implementation
  }
}

// MARK: - Use of a spec

extension HCLSpec {
  /// The value of the body for the spec.
  ///
  /// If the body is not valid for the spec, the diagnostics have errors and
  /// the value is likely to be incomplete. With no context, each reference
  /// to a variable or a function gives an error diagnostic.
  public func decode(
    _ body: any HCLBody, in context: HCLEvaluationContext? = nil
  ) -> HCLResult<CtyValue> {
    decode(body, [], context)
  }

  /// Like ``decode(_:in:)``, but the body can have content that the spec does
  /// not describe. That content comes back in the remaining body.
  ///
  /// The bodies of nested blocks are not decoded partially: the spec must
  /// describe all of their content.
  public func decodePartially(
    _ body: any HCLBody, in context: HCLEvaluationContext? = nil
  ) -> HCLResult<HCLPartial<CtyValue>> {
    let partial = body.partialContent(matching: impliedSchema)
    let value = implementation.decode(partial.value.content, [], context)
    return HCLResult(
      HCLPartial(content: value.value, remainder: partial.value.remainder),
      diagnostics: partial.diagnostics + value.diagnostics)
  }

  /// The type of the value that a decode with the spec gives.
  public var impliedType: CtyType {
    implementation.impliedType()
  }

  /// The schema that the spec implies, which a decode uses to get the
  /// content of a body.
  public var impliedSchema: HCLBodySchema {
    var schema = HCLBodySchema()
    visitSameBody { spec in
      schema.attributes.append(contentsOf: spec.implementation.attributeSchemata())
      schema.blocks.append(contentsOf: spec.implementation.blockHeaderSchemata())
    }
    return schema
  }

  /// The spec of the content of each type of block that the spec declares.
  public var blockContentSpecs: [String: HCLSpec] {
    var result: [String: HCLSpec] = [:]
    visitSameBody { spec in
      guard let content = spec.implementation.blockContentSpec else { return }
      for header in spec.implementation.blockHeaderSchemata() {
        result[header.type] = content
      }
    }
    return result
  }

  /// The source range of the value that a decode of the body uses.
  ///
  /// Use it to find a range for a diagnostic about a value that the
  /// application finds wrong after the decode. It works best with a spec for
  /// one item of a body, such as an attribute or a block.
  ///
  /// If the body is not valid for the spec, the range is a best effort.
  /// Decode the body first to report the problems.
  public func sourceRange(in body: any HCLBody) -> HCLRange {
    sourceRange(in: body, [])
  }

  /// The traversals of the variables that a decode of the body needs.
  ///
  /// Use it to fill the variables of the context only as needed, where a
  /// fixed scope is not enough. If the body is not valid for the spec, the
  /// result can be incomplete. The decode then gives error diagnostics.
  public func variables(in body: any HCLBody) -> [HCLTraversal] {
    let content = body.partialContent(matching: impliedSchema).value.content
    var result: [HCLTraversal] = []
    visitSameBody { spec in
      result.append(contentsOf: spec.implementation.variablesNeeded(content))
    }
    return result
  }

  func decode(
    _ body: any HCLBody, _ blockLabels: [BlockLabel], _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue> {
    let (content, diagnostics) = body.content(matching: impliedSchema).pair
    let value = implementation.decode(content, blockLabels, context)
    return HCLResult(value.value, diagnostics: diagnostics + value.diagnostics)
  }

  func sourceRange(in body: any HCLBody, _ blockLabels: [BlockLabel]) -> HCLRange {
    let content = body.partialContent(matching: impliedSchema).value.content
    return implementation.sourceRange(content, blockLabels)
  }

  /// Calls `visit` for the spec and for each spec under it that decodes the
  /// same body, depth first.
  func visitSameBody(_ visit: (HCLSpec) -> Void) {
    var stack = [self]
    while let spec = stack.popLast() {
      visit(spec)
      var children: [HCLSpec] = []
      spec.implementation.visitSameBodyChildren { children.append($0) }
      stack.append(contentsOf: children.reversed())
    }
  }
}

// MARK: - Objects, tuples and single values

extension HCLSpec: ExpressibleByDictionaryLiteral {
  /// A spec whose value is an object with one attribute for each key, the
  /// value of the spec of the key.
  public static func object(_ specs: [String: HCLSpec]) -> HCLSpec {
    HCLSpec(ObjectSpec(specs: specs))
  }

  /// A spec whose value is an object. See ``object(_:)``.
  public init(dictionaryLiteral elements: (String, HCLSpec)...) {
    self = .object(Dictionary(elements, uniquingKeysWith: { _, last in last }))
  }

  /// A spec whose value is a tuple with one element for each spec, the value
  /// of that spec.
  public static func tuple(_ specs: [HCLSpec]) -> HCLSpec {
    HCLSpec(TupleSpec(specs: specs))
  }

  /// A spec whose value is the value of an attribute of the body, converted
  /// to a type. A value that does not convert gives a diagnostic.
  ///
  /// If the type is a capsule type with a custom expression decoder
  /// (``HCLCustomDecode``), that decoder gives the value from the expression
  /// of the attribute.
  ///
  /// - Parameters:
  ///   - name: The name of the attribute.
  ///   - type: The type that the value converts to.
  ///   - isRequired: Whether a body without the attribute gives an error.
  public static func attribute(
    _ name: String, as type: CtyType, isRequired: Bool = false
  ) -> HCLSpec {
    HCLSpec(AttributeSpec(name: name, type: type, isRequired: isRequired))
  }

  /// A spec whose value is a fixed value. It ignores the body.
  public static func constant(_ value: CtyValue) -> HCLSpec {
    HCLSpec(ConstantSpec(value: value))
  }

  /// A spec whose value is the value of an expression. It ignores the body.
  public static func expression(_ expression: any HCLExpression) -> HCLSpec {
    HCLSpec(ExpressionSpec(expression: expression))
  }
}

// MARK: - Blocks

extension HCLSpec {
  /// A spec whose value is the value of one nested block of a type.
  ///
  /// If the block is missing, the value is null, and if the block is
  /// required, there is also an error diagnostic.
  ///
  /// - Parameters:
  ///   - type: The type name of the blocks.
  ///   - isRequired: Whether a body without the block gives an error.
  ///   - content: The spec of the body of each block.
  public static func block(
    _ type: String, isRequired: Bool = false, content: HCLSpec
  ) -> HCLSpec {
    HCLSpec(BlockSpec(typeName: type, nested: content, isRequired: isRequired))
  }

  /// A spec whose value is a list of the values of all the nested blocks of a
  /// type.
  ///
  /// - Parameters:
  ///   - type: The type name of the blocks.
  ///   - count: The numbers of blocks that are valid, such as `1...` or
  ///     `...3`.
  ///   - content: The spec of the body of each block.
  public static func blockList(
    _ type: String, count: some RangeExpression<Int> = 0..., content: HCLSpec
  ) -> HCLSpec {
    HCLSpec(BlockListSpec(typeName: type, nested: content, count: BlockCount(count)))
  }

  /// A spec whose value is a tuple of the values of all the nested blocks of
  /// a type.
  ///
  /// Unlike in ``blockList(_:count:content:)``, the values of the blocks can
  /// have different types, where the spec of the content allows any type.
  ///
  /// - Parameters:
  ///   - type: The type name of the blocks.
  ///   - count: The numbers of blocks that are valid, such as `1...` or
  ///     `...3`.
  ///   - content: The spec of the body of each block.
  public static func blockTuple(
    _ type: String, count: some RangeExpression<Int> = 0..., content: HCLSpec
  ) -> HCLSpec {
    HCLSpec(BlockTupleSpec(typeName: type, nested: content, count: BlockCount(count)))
  }

  /// A spec whose value is a set of the values of all the nested blocks of a
  /// type.
  ///
  /// - Parameters:
  ///   - type: The type name of the blocks.
  ///   - count: The numbers of blocks that are valid, such as `1...` or
  ///     `...3`.
  ///   - content: The spec of the body of each block.
  public static func blockSet(
    _ type: String, count: some RangeExpression<Int> = 0..., content: HCLSpec
  ) -> HCLSpec {
    HCLSpec(BlockSetSpec(typeName: type, nested: content, count: BlockCount(count)))
  }

  /// A spec whose value is a map of the values of all the nested blocks of a
  /// type.
  ///
  /// Each label name gives one level of maps, with the labels of the blocks
  /// as keys.
  ///
  /// - Parameters:
  ///   - type: The type name of the blocks.
  ///   - labels: A name for each label, for the diagnostics.
  ///   - content: The spec of the body of each block.
  /// - Precondition: There is at least one label name, and no part of the
  ///   content allows any type. Use ``blockObject(_:labels:content:)`` for
  ///   that.
  public static func blockMap(
    _ type: String, labels: [String], content: HCLSpec
  ) -> HCLSpec {
    HCLSpec(BlockMapSpec(typeName: type, labelNames: labels, nested: content))
  }

  /// A spec whose value is an object of the values of all the nested blocks
  /// of a type.
  ///
  /// Each label name gives one level of objects, with the labels of the
  /// blocks as attribute names. Unlike in ``blockMap(_:labels:content:)``, the
  /// values of the blocks can have different types.
  ///
  /// - Parameters:
  ///   - type: The type name of the blocks.
  ///   - labels: A name for each label, for the diagnostics.
  ///   - content: The spec of the body of each block.
  /// - Precondition: There is at least one label name.
  public static func blockObject(
    _ type: String, labels: [String], content: HCLSpec
  ) -> HCLSpec {
    HCLSpec(BlockObjectSpec(typeName: type, labelNames: labels, nested: content))
  }

  /// A spec whose value is a map of the attributes of one nested block of a
  /// type, each converted to an element type.
  ///
  /// There must be at most one block of the type, with no labels and only
  /// attributes. It is an alternative to an attribute of a map type, where
  /// block syntax is wanted.
  ///
  /// - Parameters:
  ///   - type: The type name of the blocks.
  ///   - elementType: The type of each attribute value.
  ///   - isRequired: Whether a body without the block gives an error.
  public static func blockAttributes(
    _ type: String, as elementType: CtyType, isRequired: Bool = false
  ) -> HCLSpec {
    HCLSpec(BlockAttributesSpec(typeName: type, elementType: elementType, isRequired: isRequired))
  }

  /// A spec whose value is a label of the block whose content is decoded.
  ///
  /// The label specs of one block must have consecutive indexes from zero.
  /// The greatest index sets the number of labels that the blocks must have.
  ///
  /// - Precondition: The spec is part of the content of a block.
  public static func label(_ index: Int, named name: String) -> HCLSpec {
    HCLSpec(BlockLabelSpec(index: index, name: name))
  }
}

// MARK: - Specs that change the value of another spec

extension HCLSpec {
  /// A spec that decodes another spec if the value of this one is null.
  ///
  /// Both specs must have the same implied type. What the other spec
  /// requires, such as a required attribute, applies even if this value is
  /// not null. The other spec must not describe a nested block.
  public func defaulting(to other: HCLSpec) -> HCLSpec {
    HCLSpec(DefaultSpec(primary: self, default: other))
  }

  /// A spec that evaluates an expression with the value of this one in a
  /// variable.
  ///
  /// The implied type is the type of the expression with an unknown value in
  /// the variable, so it can be imprecise.
  ///
  /// - Parameters:
  ///   - expression: The expression to evaluate.
  ///   - variable: The name of the variable.
  ///   - context: The parent of the context of the expression.
  public func transformed(
    by expression: any HCLExpression, variable: String, in context: HCLEvaluationContext? = nil
  ) -> HCLSpec {
    HCLSpec(
      TransformExpressionSpec(
        wrapped: self, expression: expression, transformContext: context, variableName: variable))
  }

  /// A spec that calls a function of one argument with the value of this one.
  ///
  /// The implied type is the return type of the function for the implied
  /// type of this spec, so it can be imprecise. An error from the function
  /// gives a diagnostic that the user cannot act on, so the function must not
  /// fail.
  public func transformed(by function: CtyFunction) -> HCLSpec {
    HCLSpec(TransformFunctionSpec(wrapped: self, function: function))
  }

  /// A spec that adds refinements to the value of this one.
  ///
  /// - Precondition: A known value satisfies the refinements. Use
  ///   ``validated(by:)`` first to reject a value that does not.
  public func refined(
    _ refine: @escaping @Sendable (inout CtyRefinements) -> Void
  ) -> HCLSpec {
    HCLSpec(RefineValueSpec(wrapped: self, refine: refine))
  }

  /// A spec that checks the value of this one.
  ///
  /// A diagnostic with no subject gets the source range of the value.
  public func validated(
    by validate: @escaping @Sendable (CtyValue) -> HCLDiagnostics
  ) -> HCLSpec {
    HCLSpec(ValidateSpec(wrapped: self, validate: validate))
  }
}
