import Cty
import HCL
import HCLExtensions

extension HCLDecCommand {
  /// The content of a spec file: its variables, its functions and its root
  /// spec.
  struct SpecFileContent {
    var variables: [String: CtyValue] = [:]
    var functions: [String: CtyFunction] = [:]
    var rootSpec: HCLSpec
  }

  /// The context of the expressions of a spec file, other than type
  /// expressions.
  static let specContext = HCLEvaluationContext(functions: specFunctions)

  /// The spec of a spec block that has errors. It gives null.
  static let errorSpec = HCLSpec.constant(.null(.dynamic))

  static func loadSpecFile(
    _ filename: String, parser: inout HCLParser
  ) -> HCLResult<SpecFileContent> {
    var (file, diagnostics) = parser.parse(contentsOf: filename, as: .native).pair
    guard let file, !diagnostics.hasErrors else {
      return HCLResult(SpecFileContent(rootSpec: errorSpec), diagnostics: diagnostics)
    }

    let (variables, functions, specBody, declarationDiagnostics) = decodeSpecDeclarations(
      file.body)
    diagnostics.append(contentsOf: declarationDiagnostics)

    let (spec, specDiagnostics) = decodeSpecRoot(specBody).pair
    diagnostics.append(contentsOf: specDiagnostics)

    return HCLResult(
      SpecFileContent(variables: variables, functions: functions, rootSpec: spec),
      diagnostics: diagnostics)
  }

  static func decodeSpecDeclarations(_ body: any HCLBody) -> (
    variables: [String: CtyValue], functions: [String: CtyFunction], remain: any HCLBody,
    diagnostics: HCLDiagnostics
  ) {
    var (decoded, diagnostics) = body.decodeUserFunctions(
      blockType: "function", context: { specContext }
    ).pair
    let functions = decoded.content
    var body = decoded.remainder

    let (partial, contentDiagnostics) = body.partialContent(
      matching: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "variables")])
    ).pair
    diagnostics.append(contentsOf: contentDiagnostics)
    body = partial.remainder

    var variables: [String: CtyValue] = [:]
    for block in partial.content.blocks {
      // The schema has only one block type, so every block is of that type.
      let (attributes, attributeDiagnostics) = block.body.attributesOnly().pair
      diagnostics.append(contentsOf: attributeDiagnostics)

      // The names are sorted, so the order of evaluation is fixed.
      for (name, attribute) in attributes.sorted(by: { $0.key < $1.key }) {
        let (value, valueDiagnostics) = attribute.expression.evaluate(in: specContext).pair
        diagnostics.append(contentsOf: valueDiagnostics)
        variables[name] = value
      }
    }

    return (variables, functions, body, diagnostics)
  }

  static func decodeSpecRoot(_ body: any HCLBody) -> HCLResult<HCLSpec> {
    var (content, diagnostics) = body.content(matching: specSchemaUnlabelled).pair

    if content.blocks.isEmpty {
      if diagnostics.hasErrors {
        // The errors probably explain why there are no blocks, so there is
        // no second message.
        return HCLResult(errorSpec, diagnostics: diagnostics)
      }
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Missing spec block",
          detail:
            "A spec file must have exactly one root block specifying how to map to a JSON value.",
          subject: body.missingItemRange))
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }

    if content.blocks.count > 1 {
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Extraneous spec block",
          detail:
            "A spec file must have exactly one root block specifying how to map to a JSON value.",
          subject: content.blocks[1].definitionRange))
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }

    let (spec, specDiagnostics) = decodeSpecBlock(content.blocks[0]).pair
    diagnostics.append(contentsOf: specDiagnostics)
    return HCLResult(spec, diagnostics: diagnostics)
  }

  /// Decodes one spec block. A spec block nests in another only as deep
  /// as the spec file, which is test data, so the recursion is bounded by
  /// the program's own input.
  static func decodeSpecBlock(_ block: HCLBlock) -> HCLResult<HCLSpec> {
    let impliedName = block.labels.first ?? ""

    switch block.type {
    case "object": return decodeObjectSpec(block.body)
    case "array": return decodeArraySpec(block.body)
    case "attr": return decodeAttrSpec(block.body, impliedName: impliedName)
    case "block": return decodeBlockSpec(block.body, impliedName: impliedName)
    case "block_list": return decodeBlockListSpec(block.body, impliedName: impliedName)
    case "block_set": return decodeBlockSetSpec(block.body, impliedName: impliedName)
    case "block_map": return decodeBlockMapSpec(block.body, impliedName: impliedName)
    case "block_attrs": return decodeBlockAttrsSpec(block.body, impliedName: impliedName)
    case "default": return decodeDefaultSpec(block.body)
    case "transform": return decodeTransformSpec(block.body)
    case "literal": return decodeLiteralSpec(block.body)
    default:
      // The cases above cover the schema, so this does not happen.
      return HCLResult(
        errorSpec,
        diagnostics: [
          HCLDiagnostic(
            severity: .error, summary: "Invalid spec block",
            detail: "Blocks of type \"\(block.type)\" are not expected here.",
            subject: block.typeRange)
        ])
    }
  }

  static func decodeObjectSpec(_ body: any HCLBody) -> HCLResult<HCLSpec> {
    var (content, diagnostics) = body.content(matching: specSchemaLabelled).pair
    var specs: [String: HCLSpec] = [:]
    for block in content.blocks {
      let (propertySpec, propertyDiagnostics) = decodeSpecBlock(block).pair
      diagnostics.append(contentsOf: propertyDiagnostics)
      specs[block.labels[0]] = propertySpec
    }
    return HCLResult(.object(specs), diagnostics: diagnostics)
  }

  static func decodeArraySpec(_ body: any HCLBody) -> HCLResult<HCLSpec> {
    var (content, diagnostics) = body.content(matching: specSchemaUnlabelled).pair
    var specs: [HCLSpec] = []
    for block in content.blocks {
      let (elementSpec, elementDiagnostics) = decodeSpecBlock(block).pair
      diagnostics.append(contentsOf: elementDiagnostics)
      specs.append(elementSpec)
    }
    return HCLResult(.tuple(specs), diagnostics: diagnostics)
  }

  private struct AttrSpecArguments: HCLDecodable {
    let name: String?
    let type: (any HCLExpression)?
    let required: Bool?

    static var hclFields: [HCLField<Self>] {
      [.attribute("name", \.name), .attribute("type", \.type), .attribute("required", \.required)]
    }

    init(from fields: HCLDecodedFields<Self>) {
      name = fields[\.name]
      type = fields[\.type]
      required = fields[\.required]
    }
  }

  static func decodeAttrSpec(_ body: any HCLBody, impliedName: String) -> HCLResult<
    HCLSpec
  > {
    var (arguments, diagnostics) = HCLDecoder().decode(AttrSpecArguments.self, from: body).pair
    guard let arguments else {
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }

    let name = arguments.name ?? impliedName
    let (type, typeDiagnostics) = evalTypeExpression(arguments.type!).pair
    diagnostics.append(contentsOf: typeDiagnostics)

    if name.isEmpty {
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Missing name in attribute spec",
          detail:
            "The name attribute is required, to specify the attribute name that is expected in an input HCL file.",
          subject: body.missingItemRange))
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }

    return HCLResult(
      .attribute(name, as: type, isRequired: arguments.required ?? false),
      diagnostics: diagnostics)
  }

  private struct BlockSpecArguments: HCLDecodable {
    let typeName: String?
    let required: Bool?
    let nested: any HCLBody

    static var hclFields: [HCLField<Self>] {
      [
        .attribute("block_type", \.typeName), .attribute("required", \.required),
        .remainingBody(\.nested),
      ]
    }

    init(from fields: HCLDecodedFields<Self>) {
      typeName = fields[\.typeName]
      required = fields[\.required]
      nested = fields[\.nested]
    }
  }

  static func decodeBlockSpec(_ body: any HCLBody, impliedName: String) -> HCLResult<
    HCLSpec
  > {
    var (arguments, diagnostics) = HCLDecoder().decode(BlockSpecArguments.self, from: body).pair
    guard let arguments else {
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }

    let (nested, nestedDiagnostics) = decodeBlockNestedSpec(arguments.nested).pair
    diagnostics.append(contentsOf: nestedDiagnostics)

    return HCLResult(
      .block(
        arguments.typeName ?? impliedName, isRequired: arguments.required ?? false, content: nested),
      diagnostics: diagnostics)
  }

  private struct BlockCollectionSpecArguments: HCLDecodable {
    let typeName: String?
    let minItems: Int?
    let maxItems: Int?
    let nested: any HCLBody

    static var hclFields: [HCLField<Self>] {
      [
        .attribute("block_type", \.typeName), .attribute("min_items", \.minItems),
        .attribute("max_items", \.maxItems), .remainingBody(\.nested),
      ]
    }

    init(from fields: HCLDecodedFields<Self>) {
      typeName = fields[\.typeName]
      minItems = fields[\.minItems]
      maxItems = fields[\.maxItems]
      nested = fields[\.nested]
    }
  }

  static func decodeBlockListSpec(_ body: any HCLBody, impliedName: String) -> HCLResult<
    HCLSpec
  > {
    decodeBlockCollectionSpec(body, impliedName: impliedName, kind: "block_list") {
      HCLSpec.blockList($0, count: $2, content: $1)
    }
  }

  static func decodeBlockSetSpec(_ body: any HCLBody, impliedName: String) -> HCLResult<
    HCLSpec
  > {
    decodeBlockCollectionSpec(body, impliedName: impliedName, kind: "block_set") {
      HCLSpec.blockSet($0, count: $2, content: $1)
    }
  }

  /// The shared body of decodeBlockListSpec and decodeBlockSetSpec, which
  /// differ only in the spec type and the message.
  private static func decodeBlockCollectionSpec(
    _ body: any HCLBody, impliedName: String, kind: String,
    make: (String, HCLSpec, Range<Int>) -> HCLSpec
  ) -> HCLResult<HCLSpec> {
    var (arguments, diagnostics) = HCLDecoder().decode(
      BlockCollectionSpecArguments.self, from: body
    ).pair
    guard let arguments else {
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }

    let typeName = arguments.typeName ?? impliedName
    let (nested, nestedDiagnostics) = decodeBlockNestedSpec(arguments.nested).pair
    diagnostics.append(contentsOf: nestedDiagnostics)

    if typeName.isEmpty {
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Missing block_type in \(kind) spec",
          detail:
            "The block_type attribute is required, to specify the block type name that is expected in an input HCL file.",
          subject: body.missingItemRange))
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }

    // In the spec file, a maximum of 0 means no limit.
    let minimum = arguments.minItems ?? 0
    var limit = Int.max
    if let maximum = arguments.maxItems, maximum > 0 {
      limit = max(minimum, maximum + 1)
    }
    return HCLResult(make(typeName, nested, minimum..<limit), diagnostics: diagnostics)
  }

  private struct BlockMapSpecArguments: HCLDecodable {
    let typeName: String?
    let labels: [String]
    let nested: any HCLBody

    static var hclFields: [HCLField<Self>] {
      [
        .attribute("block_type", \.typeName), .attribute("labels", \.labels),
        .remainingBody(\.nested),
      ]
    }

    init(from fields: HCLDecodedFields<Self>) {
      typeName = fields[\.typeName]
      labels = fields[\.labels]
      nested = fields[\.nested]
    }
  }

  static func decodeBlockMapSpec(_ body: any HCLBody, impliedName: String) -> HCLResult<
    HCLSpec
  > {
    var (arguments, diagnostics) = HCLDecoder().decode(BlockMapSpecArguments.self, from: body).pair
    guard let arguments else {
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }

    let typeName = arguments.typeName ?? impliedName
    let (nested, nestedDiagnostics) = decodeBlockNestedSpec(arguments.nested).pair
    diagnostics.append(contentsOf: nestedDiagnostics)

    if typeName.isEmpty {
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Missing block_type in block_map spec",
          detail:
            "The block_type attribute is required, to specify the block type name that is expected in an input HCL file.",
          subject: body.missingItemRange))
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }
    if arguments.labels.isEmpty {
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Invalid block label name list",
          detail: "A block_map must have at least one label specified.",
          subject: body.missingItemRange))
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }

    let spec = HCLSpec.blockMap(typeName, labels: arguments.labels, content: nested)
    if spec.impliedType.hasDynamicTypes {
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Invalid block_map spec",
          detail: "A block_map spec may not contain attributes with type 'any'.",
          subject: body.missingItemRange))
    }

    return HCLResult(spec, diagnostics: diagnostics)
  }

  static func decodeBlockNestedSpec(_ body: any HCLBody) -> HCLResult<HCLSpec> {
    var (content, diagnostics) = body.content(matching: specSchemaUnlabelled).pair

    if content.blocks.isEmpty {
      if diagnostics.hasErrors {
        // The errors probably explain why there are no blocks.
        return HCLResult(errorSpec, diagnostics: diagnostics)
      }
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Missing spec block",
          detail:
            "A block spec must have exactly one child spec specifying how to decode block contents.",
          subject: body.missingItemRange))
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }

    if content.blocks.count > 1 {
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Extraneous spec block",
          detail:
            "A block spec must have exactly one child spec specifying how to decode block contents.",
          subject: content.blocks[1].definitionRange))
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }

    let (spec, specDiagnostics) = decodeSpecBlock(content.blocks[0]).pair
    diagnostics.append(contentsOf: specDiagnostics)
    return HCLResult(spec, diagnostics: diagnostics)
  }

  private struct BlockAttrsSpecArguments: HCLDecodable {
    let typeName: String?
    let elementType: (any HCLExpression)?
    let required: Bool?

    static var hclFields: [HCLField<Self>] {
      [
        .attribute("block_type", \.typeName), .attribute("element_type", \.elementType),
        .attribute("required", \.required),
      ]
    }

    init(from fields: HCLDecodedFields<Self>) {
      typeName = fields[\.typeName]
      elementType = fields[\.elementType]
      required = fields[\.required]
    }
  }

  static func decodeBlockAttrsSpec(_ body: any HCLBody, impliedName: String) -> HCLResult<
    HCLSpec
  > {
    var (arguments, diagnostics) = HCLDecoder().decode(BlockAttrsSpecArguments.self, from: body)
      .pair
    guard let arguments else {
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }

    let typeName = arguments.typeName ?? impliedName
    let (elementType, typeDiagnostics) = evalTypeExpression(arguments.elementType!).pair
    diagnostics.append(contentsOf: typeDiagnostics)

    if typeName.isEmpty {
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Missing block_type in block_attrs spec",
          detail:
            "The block_type attribute is required, to specify the block type name that is expected in an input HCL file.",
          subject: body.missingItemRange))
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }

    return HCLResult(
      .blockAttributes(typeName, as: elementType, isRequired: arguments.required ?? false),
      diagnostics: diagnostics)
  }

  private struct LiteralSpecArguments: HCLDecodable {
    let value: CtyValue

    static var hclFields: [HCLField<Self>] { [.attribute("value", \.value)] }

    init(from fields: HCLDecodedFields<Self>) {
      value = fields[\.value]
    }
  }

  static func decodeLiteralSpec(_ body: any HCLBody) -> HCLResult<HCLSpec> {
    let (arguments, diagnostics) = HCLDecoder(context: specContext).decode(
      LiteralSpecArguments.self, from: body
    ).pair
    guard let arguments else {
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }
    return HCLResult(.constant(arguments.value), diagnostics: diagnostics)
  }

  static func decodeDefaultSpec(_ body: any HCLBody) -> HCLResult<HCLSpec> {
    var (content, diagnostics) = body.content(matching: specSchemaUnlabelled).pair

    if content.blocks.isEmpty {
      if diagnostics.hasErrors {
        // The errors probably explain why there are no blocks.
        return HCLResult(errorSpec, diagnostics: diagnostics)
      }
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Missing spec block",
          detail:
            "A default block must have at least one nested spec, each specifying a possible outcome.",
          subject: body.missingItemRange))
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }

    if content.blocks.count == 1 && !diagnostics.hasErrors {
      // hcldec panics here, because it takes the range of a second block
      // that does not exist. Here the warning points at the only block.
      diagnostics.append(
        HCLDiagnostic(
          severity: .warning, summary: "Useless default block",
          detail: "A default block with only one spec is equivalent to using that spec alone.",
          subject: content.blocks[0].definitionRange))
    }

    var spec: (HCLSpec)?
    for block in content.blocks {
      let (candidate, candidateDiagnostics) = decodeSpecBlock(block).pair
      diagnostics.append(contentsOf: candidateDiagnostics)
      if candidateDiagnostics.hasErrors {
        continue
      }
      if let primary = spec {
        spec = primary.defaulting(to: candidate)
      } else {
        spec = candidate
      }
    }

    // When every candidate has errors, the result is the error spec.
    return HCLResult(spec ?? errorSpec, diagnostics: diagnostics)
  }

  private struct TransformSpecArguments: HCLDecodable {
    let result: (any HCLExpression)?
    let nested: any HCLBody

    static var hclFields: [HCLField<Self>] {
      [.attribute("result", \.result), .remainingBody(\.nested)]
    }

    init(from fields: HCLDecodedFields<Self>) {
      result = fields[\.result]
      nested = fields[\.nested]
    }
  }

  static func decodeTransformSpec(_ body: any HCLBody) -> HCLResult<HCLSpec> {
    var (arguments, diagnostics) = HCLDecoder().decode(TransformSpecArguments.self, from: body).pair
    guard let arguments else {
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }

    let (nestedContent, nestedDiagnostics) = arguments.nested.content(
      matching: specSchemaUnlabelled
    ).pair
    diagnostics.append(contentsOf: nestedDiagnostics)

    if nestedContent.blocks.count != 1 {
      if nestedDiagnostics.hasErrors {
        // The errors probably explain why the number of blocks is wrong.
        return HCLResult(errorSpec, diagnostics: diagnostics)
      }
      diagnostics.append(
        HCLDiagnostic(
          severity: .error, summary: "Invalid transform spec",
          detail: "A transform spec block must have exactly one nested spec block.",
          subject: body.missingItemRange))
      return HCLResult(errorSpec, diagnostics: diagnostics)
    }

    let (nestedSpec, specDiagnostics) = decodeSpecBlock(nestedContent.blocks[0]).pair
    diagnostics.append(contentsOf: specDiagnostics)

    return HCLResult(
      nestedSpec.transformed(by: arguments.result!, variable: "nested", in: specContext),
      diagnostics: diagnostics)
  }

  /// The types of spec block. `block_attrs` is not in the list, as in
  /// hcldec, so a spec file cannot use it.
  static let specBlockTypes = [
    "object",
    "array",

    "literal",

    "attr",

    "block",
    "block_list",
    "block_map",
    "block_set",

    "default",
    "transform",
  ]

  static let specSchemaLabelled = HCLBodySchema(
    blocks: specBlockTypes.map { HCLBlockHeaderSchema(type: $0, labelNames: ["key"]) })

  static let specSchemaUnlabelled = HCLBodySchema(
    blocks: specBlockTypes.map { HCLBlockHeaderSchema(type: $0) })
}
