import Cty

extension HCLTypedField {
  /// The definition range of the block that the type decodes. It is an
  /// empty range if the type decodes from a body that is not in a block.
  public static func definitionRange(_ keyPath: KeyPath<Root, HCLRange> & Sendable) -> Self {
    rangeField(.definitionRange, keyPath)
  }

  /// The range of the type name of the block that the type decodes. It is
  /// an empty range if the type decodes from a body that is not in a
  /// block.
  public static func typeRange(_ keyPath: KeyPath<Root, HCLRange> & Sendable) -> Self {
    rangeField(.typeRange, keyPath)
  }

  /// The range of the label with the name, which a label field names. It
  /// is an empty range if the type decodes from a body that is not in a
  /// block.
  public static func labelRange(_ name: String, _ keyPath: KeyPath<Root, HCLRange> & Sendable)
    -> Self
  {
    rangeField(.labelRange(name), keyPath)
  }

  /// The range of the attribute with the name, or an empty range if the
  /// body does not have it.
  public static func attributeRange(_ name: String, _ keyPath: KeyPath<Root, HCLRange> & Sendable)
    -> Self
  {
    rangeField(.attributeRange(name), keyPath)
  }

  /// The range of the attribute with the name, or `nil` if the body does
  /// not have it.
  public static func attributeRange(_ name: String, _ keyPath: KeyPath<Root, HCLRange?> & Sendable)
    -> Self
  {
    optionalRangeField(.attributeRange(name), keyPath)
  }

  /// The range of the name of the attribute with the name, or an empty
  /// range if the body does not have it.
  public static func attributeNameRange(
    _ name: String, _ keyPath: KeyPath<Root, HCLRange> & Sendable
  ) -> Self {
    rangeField(.attributeNameRange(name), keyPath)
  }

  /// The range of the name of the attribute with the name, or `nil` if the
  /// body does not have it.
  public static func attributeNameRange(
    _ name: String, _ keyPath: KeyPath<Root, HCLRange?> & Sendable
  ) -> Self {
    optionalRangeField(.attributeNameRange(name), keyPath)
  }

  /// The range of the expression of the attribute with the name, or an
  /// empty range if the body does not have it.
  public static func attributeValueRange(
    _ name: String, _ keyPath: KeyPath<Root, HCLRange> & Sendable
  ) -> Self {
    rangeField(.attributeValueRange(name), keyPath)
  }

  /// The range of the expression of the attribute with the name, or `nil`
  /// if the body does not have it.
  public static func attributeValueRange(
    _ name: String, _ keyPath: KeyPath<Root, HCLRange?> & Sendable
  ) -> Self {
    optionalRangeField(.attributeValueRange(name), keyPath)
  }

  private static func rangeField(
    _ kind: Kind, _ keyPath: KeyPath<Root, HCLRange> & Sendable
  ) -> Self {
    Self(
      kind: kind, keyPath: keyPath,
      action: .range(wrap: { $0 }), absent: { _ in HCLRange.unknown })
  }

  private static func optionalRangeField(
    _ kind: Kind, _ keyPath: KeyPath<Root, HCLRange?> & Sendable
  ) -> Self {
    Self(
      kind: kind, keyPath: keyPath,
      action: .range(wrap: { HCLRange?.some($0) as Any }), absent: { _ in HCLRange?.none as Any })
  }
}
