import Cty

extension HCLTypedField {
  /// Writes the blocks that `values` gives.
  fileprivate static func blockEncoding(
    _ type: String, _ values: (@Sendable (Root) -> [any HCLCodable])?
  ) -> Encode? {
    guard let values else { return nil }
    return { root, encoder throws(HCLEncodingError) in
      try encoder.blocks(type, values(root), of: Root.self)
    }
  }
}

extension HCLTypedField where Mode == HCLDecodeOnly {
  /// A block that must be in the body once.
  public static func block<V: HCLDecodable>(_ type: String, _ keyPath: KeyPath<Root, V> & Sendable)
    -> Self
  {
    singleBlock(type, keyPath, encode: nil)
  }

  /// A block that can be in the body once. The field is `nil` if the body
  /// has no such block.
  public static func block<V: HCLDecodable>(_ type: String, _ keyPath: KeyPath<Root, V?> & Sendable)
    -> Self
  {
    optionalBlock(type, keyPath, encode: nil)
  }

  /// Any number of blocks, with one element for each block. The field is
  /// empty if the body has no such block.
  public static func block<V: HCLDecodable>(
    _ type: String, _ keyPath: KeyPath<Root, [V]> & Sendable
  ) -> Self {
    arrayBlocks(type, keyPath, encode: nil)
  }

  /// Any number of blocks, with one element for each block, in a list
  /// whose release does not recurse. The field is empty if the body has
  /// no such block.
  ///
  /// Use it for a type that contains a list of itself. See
  /// ``HCLBlockList``.
  public static func block<V: HCLDecodable>(
    _ type: String, _ keyPath: KeyPath<Root, HCLBlockList<V>> & Sendable
  ) -> Self {
    listBlocks(type, keyPath, encode: nil)
  }
}

extension HCLTypedField where Mode == HCLDecodeAndEncode {
  /// A block that must be in the body once.
  public static func block<V: HCLCodable>(_ type: String, _ keyPath: KeyPath<Root, V> & Sendable)
    -> Self
  {
    singleBlock(type, keyPath, encode: { [$0[keyPath: keyPath]] })
  }

  /// A block that can be in the body once. The field is `nil` if the body
  /// has no such block, and encoding writes no block for `nil`.
  public static func block<V: HCLCodable>(_ type: String, _ keyPath: KeyPath<Root, V?> & Sendable)
    -> Self
  {
    optionalBlock(type, keyPath, encode: { root in root[keyPath: keyPath].map { [$0] } ?? [] })
  }

  /// Any number of blocks, with one element for each block. The field is
  /// empty if the body has no such block.
  public static func block<V: HCLCodable>(_ type: String, _ keyPath: KeyPath<Root, [V]> & Sendable)
    -> Self
  {
    arrayBlocks(type, keyPath, encode: { $0[keyPath: keyPath] })
  }

  /// Any number of blocks, with one element for each block, in a list
  /// whose release does not recurse. The field is empty if the body has
  /// no such block.
  ///
  /// Use it for a type that contains a list of itself. See
  /// ``HCLBlockList``.
  public static func block<V: HCLCodable>(
    _ type: String, _ keyPath: KeyPath<Root, HCLBlockList<V>> & Sendable
  ) -> Self {
    listBlocks(type, keyPath, encode: { root in root[keyPath: keyPath].map { $0 } })
  }
}

extension HCLTypedField {
  fileprivate static func singleBlock<V: HCLDecodable>(
    _ type: String, _ keyPath: KeyPath<Root, V> & Sendable,
    encode: (@Sendable (Root) -> [any HCLCodable])?
  ) -> Self {
    Self(
      kind: .block(type), keyPath: keyPath,
      action: .block(
        BlockDecoding(
          isList: false, isOptional: false,
          decode: { blocks, state in
            HCLTyped.decodeBlock(blocks[0], state: state, as: V.self).map {
              $0.map { value in value.map { $0 as Any } }
            }
          })),
      absent: nil, blockType: V.self, encode: blockEncoding(type, encode),
      nested: Nested(type: V.self, releasesIteratively: false))
  }

  fileprivate static func optionalBlock<V: HCLDecodable>(
    _ type: String, _ keyPath: KeyPath<Root, V?> & Sendable,
    encode: (@Sendable (Root) -> [any HCLCodable])?
  ) -> Self {
    Self(
      kind: .block(type), keyPath: keyPath,
      action: .block(
        BlockDecoding(
          isList: false, isOptional: true,
          decode: { blocks, state in
            HCLTyped.decodeBlock(blocks[0], state: state, as: V.self).map {
              $0.map { value in value.map { V?.some($0) as Any } }
            }
          })),
      absent: { _ in V?.none as Any }, blockType: V.self, encode: blockEncoding(type, encode),
      nested: Nested(type: V.self, releasesIteratively: false))
  }

  fileprivate static func arrayBlocks<V: HCLDecodable>(
    _ type: String, _ keyPath: KeyPath<Root, [V]> & Sendable,
    encode: (@Sendable (Root) -> [any HCLCodable])?
  ) -> Self {
    Self(
      kind: .block(type), keyPath: keyPath,
      action: .block(
        BlockDecoding(
          isList: true, isOptional: true,
          decode: { blocks, state in
            HCLTyped.decodeBlockList(blocks, state: state, as: V.self).map {
              $0.map { list in list.map { $0 as Any } }
            }
          })),
      absent: { _ in [V]() }, blockType: V.self, encode: blockEncoding(type, encode),
      nested: Nested(type: V.self, releasesIteratively: false))
  }

  fileprivate static func listBlocks<V: HCLDecodable>(
    _ type: String, _ keyPath: KeyPath<Root, HCLBlockList<V>> & Sendable,
    encode: (@Sendable (Root) -> [any HCLCodable])?
  ) -> Self {
    Self(
      kind: .block(type), keyPath: keyPath,
      action: .block(
        BlockDecoding(
          isList: true, isOptional: true,
          decode: { blocks, state in
            HCLTyped.decodeBlockList(blocks, state: state, as: V.self).map {
              $0.map { list in list.map { HCLBlockList($0) as Any } }
            }
          })),
      absent: { _ in HCLBlockList<V>() }, blockType: V.self, encode: blockEncoding(type, encode),
      nested: Nested(type: V.self, releasesIteratively: true))
  }

  /// A label of the block that the type decodes. The labels of a type are
  /// its label fields in order. A type with label fields decodes only from
  /// a block, and a label is the empty string if the type decodes from a
  /// body that is not in a block.
  public static func label(_ name: String, _ keyPath: KeyPath<Root, String> & Sendable) -> Self {
    Self(
      kind: .label(name), keyPath: keyPath, action: .label,
      absent: { _ in "" }, label: { $0[keyPath: keyPath] })
  }
}
