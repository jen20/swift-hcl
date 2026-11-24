import Cty

extension HCLTypedField where Mode == HCLDecodeOnly {
  /// An attribute that decodes into a Swift value through
  /// `CtyValueDecoder`. The attribute is required unless `V` is an
  /// optional, which is `nil` if the body has no such attribute.
  public static func attribute<V: Decodable & SendableMetatype>(
    _ name: String, _ keyPath: KeyPath<Root, V> & Sendable
  ) -> Self {
    let absent = (V.self as? any HCLTypedOptional.Type)?.hclTypedAbsent
    return decodedAttribute(name, keyPath, required: absent == nil, absent: absent)
  }

  /// An attribute that decodes into a Swift value through
  /// `CtyValueDecoder`. The attribute is not required: the field gets the
  /// default if the body has no such attribute.
  ///
  /// - Parameters:
  ///   - name: The name of the attribute in the configuration.
  ///   - keyPath: The property that gets the value.
  ///   - defaultValue: The value of the property if the body has no such
  ///     attribute.
  public static func attribute<V: Decodable & Sendable>(
    _ name: String, _ keyPath: KeyPath<Root, V> & Sendable, default defaultValue: V
  ) -> Self {
    decodedAttribute(name, keyPath, required: false, absent: { _ in defaultValue })
  }
}

extension HCLTypedField {
  /// An attribute whose expression the field keeps, to evaluate later.
  ///
  /// The attribute is not required. If the body has no such attribute, the
  /// field gets the default, or an expression that gives null if there is
  /// no default.
  ///
  /// - Parameters:
  ///   - name: The name of the attribute in the configuration.
  ///   - keyPath: The property that gets the value.
  ///   - defaultValue: The value of the property if the body has no such
  ///     attribute.
  public static func attribute(
    _ name: String, _ keyPath: KeyPath<Root, any HCLExpression> & Sendable,
    default defaultValue: (any HCLExpression)? = nil
  ) -> Self {
    expressionAttribute(name, keyPath, wrap: { $0 }, absent: defaultValue)
  }

  /// An attribute whose expression the field keeps, to evaluate later.
  ///
  /// The attribute is not required. If the body has no such attribute, the
  /// field gets an expression that gives null.
  public static func attribute(
    _ name: String, _ keyPath: KeyPath<Root, (any HCLExpression)?> & Sendable
  ) -> Self {
    expressionAttribute(name, keyPath, wrap: { $0 }, absent: nil)
  }

  /// An attribute whose expression the field keeps, to evaluate later. The
  /// field gets the default if the body has no such attribute.
  ///
  /// - Parameters:
  ///   - name: The name of the attribute in the configuration.
  ///   - keyPath: The property that gets the value.
  ///   - defaultValue: The value of the property if the body has no such
  ///     attribute.
  public static func attribute(
    _ name: String, _ keyPath: KeyPath<Root, (any HCLExpression)?> & Sendable,
    default defaultValue: (any HCLExpression)?
  ) -> Self {
    expressionAttribute(name, keyPath, wrap: { $0 }, absent: .some(defaultValue))
  }

  /// An attribute that the field keeps as it is. The attribute is not
  /// required: the field gets the default if the body has no such
  /// attribute.
  ///
  /// - Parameters:
  ///   - name: The name of the attribute in the configuration.
  ///   - keyPath: The property that gets the value.
  ///   - defaultValue: The value of the property if the body has no such
  ///     attribute.
  public static func attribute(
    _ name: String, _ keyPath: KeyPath<Root, HCLAttribute?> & Sendable,
    default defaultValue: HCLAttribute? = nil
  ) -> Self {
    Self(
      kind: .attribute(name), keyPath: keyPath,
      action: .attribute(
        required: false, decode: { attribute, _ in HCLResult(HCLAttribute?.some(attribute)) }),
      absent: { _ in defaultValue as Any })
  }

  /// An attribute that decodes into `V`.
  fileprivate static func decodedAttribute<V: Decodable & SendableMetatype>(
    _ name: String, _ keyPath: KeyPath<Root, V> & Sendable, required: Bool,
    absent: (@Sendable (HCLRange) -> Any)?
  ) -> Self {
    Self(
      kind: .attribute(name), keyPath: keyPath,
      action: .attribute(
        required: required,
        decode: { attribute, context in
          let (value, diagnostics) = HCLTyped.decodedValue(
            attribute.expression, context: context, as: V.self
          ).pair
          return HCLResult(value.map { $0 as Any }, diagnostics: diagnostics)
        }),
      absent: absent)
  }

  /// An attribute whose expression the field keeps. If the body has no
  /// such attribute, the field gets `absent`, or an expression that gives
  /// null if `absent` is `nil`.
  private static func expressionAttribute<V: Sendable>(
    _ name: String, _ keyPath: KeyPath<Root, V> & Sendable,
    wrap: @escaping @Sendable (any HCLExpression) -> V, absent: V?
  ) -> Self {
    Self(
      kind: .attribute(name), keyPath: keyPath,
      action: .attribute(
        required: false,
        decode: { attribute, _ in HCLResult(wrap(attribute.expression)) }),
      absent: { missingItemRange in
        // The field gets an expression that gives null, so that the
        // caller can deal with a missing attribute in cty and not in Swift.
        absent ?? wrap(HCLConstantExpression(.null(.dynamic), range: missingItemRange))
      })
  }
}
