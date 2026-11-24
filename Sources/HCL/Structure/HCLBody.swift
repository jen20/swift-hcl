import Cty

/// A parsed file: its body and its source bytes.
public struct HCLFile: Sendable {
  /// The body of the file.
  public var body: any HCLBody

  /// The source bytes of the file.
  public var bytes: [UInt8]

  /// Creates a parsed file.
  public init(body: any HCLBody, bytes: [UInt8]) {
    self.body = body
    self.bytes = bytes
  }
}

/// A block in a body.
public struct HCLBlock: Sendable {
  /// The block type name.
  public var type: String

  /// The labels.
  public var labels: [String]

  /// The body of the block.
  public var body: any HCLBody

  /// The range that an editor can treat as the definition of the block.
  public var definitionRange: HCLRange

  /// The range of the block type name.
  public var typeRange: HCLRange

  /// The range of each label.
  public var labelRanges: [HCLRange]

  /// The range of the opening brace of the body. A diagnostic for a
  /// missing label points here.
  public var openBraceRange: HCLRange

  /// Creates a block.
  public init(
    type: String,
    labels: [String] = [],
    body: any HCLBody,
    definitionRange: HCLRange = .unknown,
    typeRange: HCLRange = .unknown,
    labelRanges: [HCLRange] = [],
    openBraceRange: HCLRange = .unknown
  ) {
    self.type = type
    self.labels = labels
    self.body = body
    self.definitionRange = definitionRange
    self.typeRange = typeRange
    self.labelRanges = labelRanges
    self.openBraceRange = openBraceRange
  }
}

/// A body: the attributes and blocks of a file or a block.
///
/// A body has no meaning without a schema, so its methods give its content
/// for a schema.
public protocol HCLBody: Sendable {
  /// The content of the body for the schema. It gives diagnostics for
  /// content that the schema does not allow. The content is valid even
  /// with diagnostics, but the caller must still show them.
  func content(matching schema: HCLBodySchema) -> HCLResult<HCLBodyContent>

  /// Like ``content(matching:)``, but content that the schema does not name is
  /// allowed and comes back in the remaining body.
  func partialContent(matching schema: HCLBodySchema) -> HCLResult<HCLPartial<HCLBodyContent>>

  /// All of the content of the body as attributes, with no schema.
  ///
  /// A syntax that can tell blocks from attributes gives diagnostics for
  /// blocks. Duplicate attributes and other problems also give diagnostics.
  func attributesOnly() -> HCLResult<[String: HCLAttribute]>

  /// A range where a missing attribute or block could go, for diagnostics.
  var missingItemRange: HCLRange { get }

  /// Whether the content of the body is not known yet. The default is
  /// `false`.
  ///
  /// An ``HCLSpec`` that decodes blocks gives an unknown value if
  /// the body of one of them is unknown.
  var isUnknown: Bool { get }

  /// The marks for a value that is decoded from the body. The default is
  /// no marks.
  ///
  /// An ``HCLSpec`` that decodes blocks into a collection or an
  /// object adds these marks to the value of each block.
  var valueMarks: CtyValueMarks { get }

  /// The blocks that contain the position, the outermost first and the
  /// innermost last. The default is no blocks.
  func blocks(at position: HCLPosition) -> [HCLBlock]

  /// The attribute that contains the position, or `nil`, which is the
  /// default.
  func attribute(at position: HCLPosition) -> HCLAttribute?

  /// The expression that contains the position and that no other expression
  /// contains, or `nil`, which is the default.
  func outermostExpression(at position: HCLPosition) -> (any HCLExpression)?

  /// A short description of the place of a byte offset in the body, such as
  /// the block that contains it, or `nil`, which is the default.
  ///
  /// ``HCLDiagnosticTextWriter`` shows it after the line number.
  func contextDescription(at offset: Int) -> String?
}

// The defaults, for a body that has no source or that cannot be unknown.
extension HCLBody {
  public var isUnknown: Bool { false }

  public var valueMarks: CtyValueMarks { CtyValueMarks() }

  public func blocks(at position: HCLPosition) -> [HCLBlock] { [] }

  public func attribute(at position: HCLPosition) -> HCLAttribute? { nil }

  public func outermostExpression(at position: HCLPosition) -> (any HCLExpression)? { nil }

  public func contextDescription(at offset: Int) -> String? { nil }
}

/// What was read from a body, and the rest of the body.
public struct HCLPartial<Content> {
  /// What was read.
  public var content: Content

  /// A body with the attributes and blocks that were not read.
  public var remainder: any HCLBody

  /// Creates a partial content value.
  public init(content: Content, remainder: any HCLBody) {
    self.content = content
    self.remainder = remainder
  }
}

extension HCLPartial: Sendable where Content: Sendable {}

/// The content of a body for a schema.
public struct HCLBodyContent: Sendable {
  /// The attributes, by name.
  ///
  /// A dictionary compares keys by canonical equivalence, so two names that
  /// differ only in their Unicode normalization, such as "é" in NFC and in
  /// NFD, are one key here. The bodies match names against a schema by
  /// their Unicode scalars.
  public var attributes: [String: HCLAttribute]

  /// The blocks, in order.
  public var blocks: [HCLBlock]

  /// A range where a missing attribute or block could go.
  public var missingItemRange: HCLRange

  /// Creates a body content value.
  public init(
    attributes: [String: HCLAttribute] = [:],
    blocks: [HCLBlock] = [],
    missingItemRange: HCLRange = .unknown
  ) {
    self.attributes = attributes
    self.blocks = blocks
    self.missingItemRange = missingItemRange
  }
}

/// An attribute in a body.
public struct HCLAttribute: Sendable {
  /// The attribute name.
  public var name: String

  /// The expression of the attribute.
  public var expression: any HCLExpression

  /// The range of the whole attribute.
  public var range: HCLRange

  /// The range of the attribute name.
  public var nameRange: HCLRange

  /// Creates an attribute.
  public init(
    name: String,
    expression: any HCLExpression,
    range: HCLRange = .unknown,
    nameRange: HCLRange = .unknown
  ) {
    self.name = name
    self.expression = expression
    self.range = range
    self.nameRange = nameRange
  }
}

/// An expression: a value or a computation in configuration, which gives a
/// value in an evaluation context.
public protocol HCLExpression: Sendable {
  /// The value of the expression in the context.
  ///
  /// With no context, the expression can use only constants, and gives
  /// diagnostics for anything else. A context whose variables are `nil`
  /// gives a diagnostic that variables are not allowed. A context with
  /// variables gives a "not found" diagnostic for a missing variable.
  func evaluate(in context: HCLEvaluationContext?) -> HCLResult<CtyValue>

  /// The variables that the expression uses, as absolute traversals. A
  /// caller can use them to fill the context selectively.
  var variables: [HCLTraversal] { get }

  /// The range of the whole expression.
  var range: HCLRange { get }

  /// The range of the start of the expression.
  var startRange: HCLRange { get }

  /// The expression that this one wraps, one level down, or `nil`, which is
  /// the default.
  ///
  /// A wrapper changes how an expression evaluates, but not its structure.
  /// An extension uses one to give local variables to part of the
  /// configuration. The static properties of a wrapper have the values of
  /// the wrapped expression, unless the wrapper implements them.
  var wrappedExpression: (any HCLExpression)? { get }

  /// The expression as an absolute traversal, such as `var.region` or
  /// `local.list[0]`, or `nil` if it is not one.
  ///
  /// A type that implements this supports at least attribute and index
  /// steps. ``requireStaticTraversal()`` gives a diagnostic in place of
  /// `nil`.
  var staticTraversal: HCLTraversal? { get }

  /// The expression as an absolute traversal pattern, or `nil` if it is not
  /// one. A pattern can have wildcard steps, which are
  /// ``HCLTraversalStep/splat(range:)`` steps, such as `foo[*].bar`.
  ///
  /// The default is ``staticTraversal``, because each traversal is also a
  /// pattern.
  var staticTraversalPattern: HCLTraversal? { get }

  /// The expression as a function call, such as `f(a, b)`, or `nil` if it
  /// is not one.
  var staticCall: HCLStaticCall? { get }

  /// The element expressions of a list construct, such as `[a, b]`, or
  /// `nil` if the expression is not one.
  var staticElements: [any HCLExpression]? { get }

  /// The key and value expressions of a map construct, such as `{ a = b }`,
  /// in source order, or `nil` if the expression is not one.
  var staticPairs: [HCLKeyValuePair]? { get }
}

extension HCLExpression {
  /// The value of an expression that uses only constants.
  ///
  /// It gives diagnostics for a variable or a function call.
  public func evaluate() -> HCLResult<CtyValue> {
    evaluate(in: nil)
  }
}

extension Array where Element == HCLBlock {
  /// The blocks grouped by type, each group in order.
  func byType() -> [String: [HCLBlock]] {
    Dictionary(grouping: self, by: \.type)
  }
}
