// Each method makes a best effort. It may not find a result for every
// position or every syntax.
extension HCLFile {
  /// The blocks that contain the position, the outermost first and the
  /// innermost last.
  ///
  /// The first block is the same as ``outermostBlock(at:)`` and the last
  /// is the same as ``innermostBlock(at:)``. The result is empty if no
  /// block contains the position.
  public func blocks(at position: HCLPosition) -> [HCLBlock] {
    body.blocks(at: position)
  }

  /// The top-level block that contains the position, or `nil`.
  public func outermostBlock(at position: HCLPosition) -> HCLBlock? {
    body.blocks(at: position).first
  }

  /// The most deeply nested block that contains the position, or `nil`.
  public func innermostBlock(at position: HCLPosition) -> HCLBlock? {
    body.blocks(at: position).last
  }

  /// The expression that contains the position and that no other
  /// expression contains, or `nil`.
  public func outermostExpression(at position: HCLPosition) -> (any HCLExpression)? {
    body.outermostExpression(at: position)
  }

  /// The attribute definition that contains the position, or `nil`.
  public func attribute(at position: HCLPosition) -> HCLAttribute? {
    body.attribute(at: position)
  }
}
