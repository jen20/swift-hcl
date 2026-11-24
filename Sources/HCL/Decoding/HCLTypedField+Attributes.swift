import Cty

extension HCLTypedField where Mode == HCLDecodeOnly {
  /// An attribute that decodes into a Swift value through
  /// `CtyValueDecoder`. The attribute is required unless `V` is an
  /// optional, which is `nil` if the body has no such attribute.
  public static func attribute<V: Decodable & SendableMetatype>(
    _ name: String, _ keyPath: KeyPath<Root, V> & Sendable
  ) -> Self {
    let absent = (V.self as? any HCLTypedOptional.Type)?.hclTypedAbsent
    return decodedAttribute(name, keyPath, required: absent == nil, absent: absent, encode: nil)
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
    decodedAttribute(
      name, keyPath, required: false, absent: { _ in defaultValue }, encode: nil)
  }
}

extension HCLTypedField where Mode == HCLDecodeAndEncode {
  /// A required attribute that decodes into a Swift value through
  /// `CtyValueDecoder`, and encodes through `CtyValueEncoder`.
  public static func attribute<V: Codable & SendableMetatype>(
    _ name: String, _ keyPath: KeyPath<Root, V> & Sendable
  ) -> Self {
    decodedAttribute(
      name, keyPath, required: true, absent: nil,
      encode: { root in try HCLTyped.encodedValue(root[keyPath: keyPath]) })
  }

  /// An attribute that decodes into a Swift value through
  /// `CtyValueDecoder`, and encodes through `CtyValueEncoder`. The
  /// attribute is not required: the field is `nil` if the body has no such
  /// attribute, and encoding leaves out a `nil` field.
  public static func attribute<V: Codable & SendableMetatype>(
    _ name: String, _ keyPath: KeyPath<Root, V?> & Sendable
  ) -> Self {
    optionalValue(name, keyPath, hasDefault: false) { _ in V?.none as Any }
  }

  /// An attribute that decodes into a Swift value through
  /// `CtyValueDecoder`, and encodes through `CtyValueEncoder`. The
  /// attribute is not required: the field gets the default if the body has
  /// no such attribute.
  ///
  /// - Parameters:
  ///   - name: The name of the attribute in the configuration.
  ///   - keyPath: The property that gets the value.
  ///   - defaultValue: The value of the property if the body has no such
  ///     attribute.
  public static func attribute<V: Codable & Sendable>(
    _ name: String, _ keyPath: KeyPath<Root, V> & Sendable, default defaultValue: V
  ) -> Self {
    decodedAttribute(
      name, keyPath, required: false, absent: { _ in defaultValue },
      encode: { root in try HCLTyped.encodedValue(root[keyPath: keyPath]) })
  }

  /// An attribute that decodes into a Swift value through
  /// `CtyValueDecoder`, and encodes through `CtyValueEncoder`. The
  /// attribute is not required: the field gets the default if the body has
  /// no such attribute. Encoding leaves out a `nil` field, unless the
  /// default is not `nil`: then it writes null.
  ///
  /// - Parameters:
  ///   - name: The name of the attribute in the configuration.
  ///   - keyPath: The property that gets the value.
  ///   - defaultValue: The value of the property if the body has no such
  ///     attribute.
  public static func attribute<V: Codable & Sendable>(
    _ name: String, _ keyPath: KeyPath<Root, V?> & Sendable, default defaultValue: V?
  ) -> Self {
    optionalValue(name, keyPath, hasDefault: defaultValue != nil) { _ in defaultValue as Any }
  }

  /// An optional attribute. Encoding leaves out `nil`, unless the
  /// default is not `nil`: then it writes null, which decodes as `nil`.
  private static func optionalValue<V: Codable & SendableMetatype>(
    _ name: String, _ keyPath: KeyPath<Root, V?> & Sendable, hasDefault: Bool,
    absent: @escaping @Sendable (HCLRange) -> Any
  ) -> Self {
    decodedAttribute(
      name, keyPath, required: false, absent: absent,
      encode: { root in
        if let value = root[keyPath: keyPath] {
          return try HCLTyped.encodedValue(value)
        }
        return hasDefault ? .null(try CtyType.implied(by: V.self)) : nil
      })
  }
}

extension HCLTypedField {
  /// An attribute whose expression the field keeps, to evaluate later.
  ///
  /// The attribute is not required. If the body has no such attribute, the
  /// field gets the default, or an expression that gives null if there is
  /// no default. Encoding leaves the attribute out.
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
  /// field gets an expression that gives null. Encoding leaves the
  /// attribute out.
  public static func attribute(
    _ name: String, _ keyPath: KeyPath<Root, (any HCLExpression)?> & Sendable
  ) -> Self {
    expressionAttribute(name, keyPath, wrap: { $0 }, absent: nil)
  }

  /// An attribute whose expression the field keeps, to evaluate later. The
  /// field gets the default if the body has no such attribute. Encoding
  /// leaves the attribute out.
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
  /// attribute. Encoding leaves it out.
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

  /// An attribute that decodes into `V`, and that encodes with `encode`,
  /// or not at all if `encode` is `nil`.
  fileprivate static func decodedAttribute<V: Decodable & SendableMetatype>(
    _ name: String, _ keyPath: KeyPath<Root, V> & Sendable, required: Bool,
    absent: (@Sendable (HCLRange) -> Any)?, encode: (@Sendable (Root) throws -> CtyValue?)?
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
      absent: absent, encode: encode.map { value in attributeEncoding(name, value) })
  }

  /// Writes the attribute with the value, unless the value is `nil`.
  fileprivate static func attributeEncoding(
    _ name: String, _ value: @escaping @Sendable (Root) throws -> CtyValue?
  ) -> Encode {
    { root, encoder throws(HCLEncodingError) in
      try writeAttribute(name, into: &encoder) { try value(root) }
    }
  }

  /// Writes the attribute with the value, unless the value is `nil`.
  static func writeAttribute(
    _ name: String, into encoder: inout HCLTyped.ContentEncoder, _ value: () throws -> CtyValue?
  ) throws(HCLEncodingError) {
    let encoded: CtyValue?
    do {
      encoded = try value()
    } catch {
      throw HCLEncodingError(Root.self, name: name, .invalidValue(error))
    }
    if let encoded {
      try encoder.attribute(name, encoded, of: Root.self)
    }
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
