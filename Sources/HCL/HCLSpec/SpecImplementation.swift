import Cty

/// The part of an ``HCLSpec`` that depends on its kind.
protocol SpecImplementation: Sendable {
  /// The value of the content, in the context of the labels of its block
  /// (empty for a body that is not in a block).
  func decode(
    _ content: HCLBodyContent, _ blockLabels: [BlockLabel], _ context: HCLEvaluationContext?
  ) -> HCLResult<CtyValue>

  /// The type of the value that ``decode(_:_:_:)`` gives.
  func impliedType() -> CtyType

  /// The source range of the value that ``decode(_:_:_:)`` gives, or a
  /// place to insert a missing item.
  func sourceRange(_ content: HCLBodyContent, _ blockLabels: [BlockLabel]) -> HCLRange

  /// Calls `visit` for each nested spec that decodes the same body as this
  /// spec. It does not visit the content specs of blocks.
  func visitSameBodyChildren(_ visit: (HCLSpec) -> Void)

  /// The attributes of the body that the spec needs.
  func attributeSchemata() -> [HCLAttributeSchema]

  /// The blocks of the body that the spec needs.
  func blockHeaderSchemata() -> [HCLBlockHeaderSchema]

  /// The spec of the content of those blocks.
  var blockContentSpec: HCLSpec? { get }

  /// The variables of the context that the spec can use.
  func variablesNeeded(_ content: HCLBodyContent) -> [HCLTraversal]
}

// The defaults, for a spec that needs nothing from the body.
extension SpecImplementation {
  func visitSameBodyChildren(_ visit: (HCLSpec) -> Void) {}

  func attributeSchemata() -> [HCLAttributeSchema] { [] }

  func blockHeaderSchemata() -> [HCLBlockHeaderSchema] { [] }

  var blockContentSpec: HCLSpec? { nil }

  func variablesNeeded(_ content: HCLBodyContent) -> [HCLTraversal] { [] }
}

/// The label of the block whose body a spec decodes, with its range.
struct BlockLabel: Sendable {
  var value: String
  var range: HCLRange

  /// The labels of the block, with their ranges.
  static func labels(of block: HCLBlock) -> [BlockLabel] {
    zip(block.labels, block.labelRanges).map { BlockLabel(value: $0, range: $1) }
  }
}

/// The least and the greatest number of blocks that are valid.
struct BlockCount: Sendable {
  var minimum: Int
  /// `nil` if there is no limit.
  var maximum: Int?

  init(_ range: some RangeExpression<Int>) {
    let bounds = range.relative(to: 0..<Int.max)
    minimum = bounds.lowerBound
    maximum = bounds.upperBound == Int.max ? nil : bounds.upperBound - 1
  }
}
