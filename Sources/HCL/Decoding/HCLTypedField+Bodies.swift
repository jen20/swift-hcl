import Cty

extension HCLTypedField where Mode == HCLDecodeOnly {
  /// The content of the body that the other fields do not hold, decoded
  /// into a type.
  public static func remainingBody<V: HCLDecodable>(_ keyPath: KeyPath<Root, V> & Sendable) -> Self
  {
    bodyField(.remainingBody, keyPath, HCLTyped.bodyDecoding(V.self), nested: V.self)
  }

  /// The attributes of the body that the other fields do not hold, decoded
  /// into Swift values. The body cannot have other blocks.
  public static func remainingBody<V: Decodable & SendableMetatype>(
    _ keyPath: KeyPath<Root, [String: V]> & Sendable
  ) -> Self {
    bodyField(.remainingBody, keyPath, HCLTyped.bodyDecoding([String: V].self))
  }
}

extension HCLTypedField where Mode == HCLDecodeAndEncode {
  /// The content of the body that the other fields do not hold, decoded
  /// into a type. Encoding writes the fields of the type into the body,
  /// in the place of this field.
  public static func remainingBody<V: HCLCodable>(_ keyPath: KeyPath<Root, V> & Sendable) -> Self {
    bodyField(
      .remainingBody, keyPath, HCLTyped.bodyDecoding(V.self), nested: V.self,
      encode: { root, encoder throws(HCLEncodingError) in
        try HCLTyped.validFieldModel(for: V.self).encode(root[keyPath: keyPath], into: &encoder)
      })
  }

  /// The attributes of the body that the other fields do not hold, decoded
  /// into Swift values. The body cannot have other blocks. Encoding writes
  /// the attributes in the order of their names.
  public static func remainingBody<V: Codable & SendableMetatype>(
    _ keyPath: KeyPath<Root, [String: V]> & Sendable
  ) -> Self {
    bodyField(
      .remainingBody, keyPath, HCLTyped.bodyDecoding([String: V].self),
      encode: { root, encoder throws(HCLEncodingError) in
        let attributes = root[keyPath: keyPath].sorted {
          $0.key.utf8.lexicographicallyPrecedes($1.key.utf8)
        }
        for (name, value) in attributes {
          try writeAttribute(name, into: &encoder) { try HCLTyped.encodedValue(value) }
        }
      })
  }
}

extension HCLTypedField {
  /// The content of the body that the other fields do not hold. With such a
  /// field, the body can have other content.
  public static func remainingBody(_ keyPath: KeyPath<Root, any HCLBody> & Sendable) -> Self {
    bodyField(.remainingBody, keyPath, HCLTyped.bodyDecoding { $0 })
  }

  /// The content of the body that the other fields do not hold.
  public static func remainingBody(_ keyPath: KeyPath<Root, (any HCLBody)?> & Sendable) -> Self {
    bodyField(.remainingBody, keyPath, HCLTyped.bodyDecoding { $0 })
  }

  /// The attributes of the body that the other fields do not hold. The
  /// body cannot have other blocks.
  public static func remainingBody(_ keyPath: KeyPath<Root, [String: HCLAttribute]> & Sendable)
    -> Self
  {
    bodyField(.remainingBody, keyPath, HCLTyped.bodyDecoding([String: HCLAttribute].self))
  }

  /// The expressions of the attributes of the body that the other fields
  /// do not hold. The body cannot have other blocks.
  public static func remainingBody(_ keyPath: KeyPath<Root, [String: any HCLExpression]> & Sendable)
    -> Self
  {
    bodyField(.remainingBody, keyPath, HCLTyped.bodyDecoding([String: any HCLExpression].self))
  }

  /// The whole body. A body field does not allow other content: use a
  /// remaining body field too for that, which then has the same content.
  public static func body(_ keyPath: KeyPath<Root, any HCLBody> & Sendable) -> Self {
    bodyField(.body, keyPath, HCLTyped.bodyDecoding { $0 })
  }

  /// The whole body.
  public static func body(_ keyPath: KeyPath<Root, (any HCLBody)?> & Sendable) -> Self {
    bodyField(.body, keyPath, HCLTyped.bodyDecoding { $0 })
  }

  /// The whole body, decoded into a type.
  public static func body<V: HCLDecodable>(_ keyPath: KeyPath<Root, V> & Sendable) -> Self {
    bodyField(.body, keyPath, HCLTyped.bodyDecoding(V.self), nested: V.self)
  }

  /// The attributes of the whole body, decoded into Swift values.
  public static func body<V: Decodable & SendableMetatype>(
    _ keyPath: KeyPath<Root, [String: V]> & Sendable
  ) -> Self {
    bodyField(.body, keyPath, HCLTyped.bodyDecoding([String: V].self))
  }

  /// The attributes of the whole body.
  public static func body(_ keyPath: KeyPath<Root, [String: HCLAttribute]> & Sendable) -> Self {
    bodyField(.body, keyPath, HCLTyped.bodyDecoding([String: HCLAttribute].self))
  }

  /// The expressions of the attributes of the whole body.
  public static func body(_ keyPath: KeyPath<Root, [String: any HCLExpression]> & Sendable) -> Self
  {
    bodyField(.body, keyPath, HCLTyped.bodyDecoding([String: any HCLExpression].self))
  }

  fileprivate static func bodyField<V>(
    _ kind: Kind, _ keyPath: KeyPath<Root, V> & Sendable,
    _ decode:
      @escaping @Sendable (any HCLBody, HCLTyped.DecodingState) -> Trampoline<HCLResult<V?>>,
    nested: (any HCLDecodable.Type)? = nil, encode: Encode? = nil
  ) -> Self {
    Self(
      kind: kind, keyPath: keyPath,
      action: .body { body, state in
        decode(body, state).map { $0.map { value in value.map { $0 as Any } } }
      },
      absent: nil, encode: encode,
      nested: nested.map { Nested(type: $0, releasesIteratively: false) })
  }
}
