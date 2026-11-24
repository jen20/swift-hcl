import Cty

/// A field of an ``HCLDecodable`` type and the configuration item that it
/// holds. Use it as ``HCLField`` or ``HCLCodableField``.
///
/// Make a field with the factory function for its kind, such as
/// `attribute(_:_:)` or `block(_:_:)`. The type of the field decides how it
/// decodes, how it encodes, and the value that it gets when the body does
/// not set it.
public struct HCLTypedField<Root, Mode: HCLFieldMode>: Sendable {
  /// The configuration item that a field holds.
  enum Kind: Hashable, Sendable {
    case attribute(String)
    case block(String)
    case label(String)
    /// The content of the body that the other fields do not hold.
    case remainingBody
    /// The whole body.
    case body
    case definitionRange
    case typeRange
    /// The range of the label with the name.
    case labelRange(String)
    /// The range of the attribute with the name.
    case attributeRange(String)
    /// The range of the name of the attribute with the name.
    case attributeNameRange(String)
    /// The range of the expression of the attribute with the name.
    case attributeValueRange(String)
  }

  let kind: Kind

  let keyPath: any PartialKeyPath<Root> & Sendable

  /// The type that a block decodes into, for a block field.
  let blockType: (any HCLDecodable.Type)?

  let action: Action

  /// Writes the field of a value into the content of its body. It is
  /// `nil` for a field that does not encode.
  let encode: Encode?

  /// The label that a label field gives the block of a value.
  let label: (@Sendable (Root) -> String)?

  /// How a field writes its value into the content of a body.
  typealias Encode =
    @Sendable (Root, inout HCLTyped.ContentEncoder) throws(HCLEncodingError) -> Void

  /// The type that the field holds and decodes as an ``HCLDecodable``,
  /// and whether the release of the field releases its values without
  /// recursion. Decoding uses it to find a type that contains itself.
  let nested: Nested?

  /// The value of the field when the body does not set it, from the range
  /// of the missing item. It is `nil` if the field must be set, so that a
  /// body without it has an error.
  let absent: (@Sendable (HCLRange) -> Any)?

  init(
    kind: Kind, keyPath: any PartialKeyPath<Root> & Sendable,
    action: Action, absent: (@Sendable (HCLRange) -> Any)?,
    blockType: (any HCLDecodable.Type)? = nil, encode: Encode? = nil,
    label: (@Sendable (Root) -> String)? = nil, nested: Nested? = nil
  ) {
    self.kind = kind
    self.keyPath = keyPath
    self.action = action
    self.absent = absent
    self.blockType = blockType
    self.encode = encode
    self.label = label
    self.nested = nested
  }

  /// A type that a field holds and decodes as an ``HCLDecodable``.
  struct Nested: Sendable {
    var type: any HCLDecodable.Type
    /// Whether the release of the field releases the values of the type
    /// without recursion, as an ``HCLBlockList`` does.
    var releasesIteratively: Bool
  }

  /// What decoding does with a field. Each decoding gives the value of the
  /// field, or `nil` with an error diagnostic.
  enum Action: Sendable {
    /// Decodes the attribute.
    case attribute(
      required: Bool,
      decode: @Sendable (HCLAttribute, HCLEvaluationContext?) -> HCLResult<Any?>)
    /// Decodes the blocks of the type.
    case block(BlockDecoding)
    /// Gets a label.
    case label
    /// Gets a range, as the value that `wrap` gives.
    case range(wrap: @Sendable (HCLRange) -> Any)
    /// Decodes a body.
    case body(@Sendable (any HCLBody, HCLTyped.DecodingState) -> Trampoline<HCLResult<Any?>>)
  }

  /// How a block field decodes.
  struct BlockDecoding: Sendable {
    /// Whether the field is a list.
    var isList: Bool
    /// Whether the field can hold no block.
    var isOptional: Bool
    /// Decodes the blocks. There is at least one block, and at most one if
    /// the field is not a list.
    var decode: @Sendable ([HCLBlock], HCLTyped.DecodingState) -> Trampoline<HCLResult<Any?>>
  }
}

/// An optional, whose attribute is not required.
protocol HCLTypedOptional {
  /// Gives the optional with no value, as `Any`, for a missing attribute.
  static var hclTypedAbsent: @Sendable (HCLRange) -> Any { get }
}

extension Optional: HCLTypedOptional {
  static var hclTypedAbsent: @Sendable (HCLRange) -> Any { { _ in Self.none as Any } }
}
