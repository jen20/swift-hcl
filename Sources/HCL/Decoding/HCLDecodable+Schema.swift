extension HCLDecodable {
  /// The schema of the body that the type decodes from.
  ///
  /// The schema has the attributes and the block types in the order of
  /// their names. An attribute is required unless its field is optional,
  /// has a default, or keeps an expression or an attribute.
  ///
  /// - Precondition: The field list of the type and of every type that it
  ///   can contain is valid.
  public static var hclBodySchema: HCLBodySchema {
    HCLTyped.validFieldModel(for: Self.self).validSchema().schema
  }

  /// Whether the body can have content that is not in ``hclBodySchema``:
  /// whether the type has a field for the remaining body.
  ///
  /// - Precondition: The field list of the type and of every type that it
  ///   can contain is valid.
  public static var hclAllowsOtherContent: Bool {
    HCLTyped.validFieldModel(for: Self.self).validSchema().allowsOtherContent
  }
}
