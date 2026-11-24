import Cty

extension HCLSyntax.Body {
  /// The blocks that contain the position, the outermost first. The range
  /// of a block goes from its type name to its closing brace.
  public func blocks(at position: HCLPosition) -> [HCLBlock] {
    syntaxBlocks(at: position).map { HCLBlock($0) }
  }

  /// The attribute definition that contains the position, in the body of the
  /// innermost block at the position, or `nil`.
  public func attribute(at position: HCLPosition) -> HCLAttribute? {
    syntaxAttribute(at: position).map { HCLAttribute($0) }
  }

  /// The expression of the attribute at the position, if the expression
  /// contains the position, or `nil`.
  public func outermostExpression(at position: HCLPosition) -> (any HCLExpression)? {
    guard let attribute = syntaxAttribute(at: position),
      attribute.expression.range.contains(position)
    else {
      return nil
    }
    return attribute.expression
  }

  /// The type and the quoted labels of the top-level block that contains
  /// the offset, or `nil` if no block does.
  public func contextDescription(at offset: Int) -> String? {
    guard let block = blocks.first(where: { $0.range.contains(offset: offset) }) else {
      return nil
    }
    return ([block.type] + block.labels.map { quoteString($0) }).joined(separator: " ")
  }

  private func syntaxBlocks(at position: HCLPosition) -> [HCLSyntax.Block] {
    var list: [HCLSyntax.Block] = []
    var current = self
    while let block = current.blocks.first(where: { $0.range.contains(position) }) {
      list.append(block)
      current = block.body
    }
    return list
  }

  /// The attribute that contains the position, in the body of the
  /// innermost block at the position or else in this body.
  private func syntaxAttribute(at position: HCLPosition) -> HCLSyntax.Attribute? {
    let searchBody = syntaxBlocks(at: position).last?.body ?? self
    return searchBody.attributes.values.first { $0.range.contains(position) }
  }
}
