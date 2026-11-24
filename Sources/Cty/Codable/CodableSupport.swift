// The bridge works through Codable, and these marker protocols let it see
// the Swift types that need their own rules: optionals, dictionaries and
// sets.

/// An optional, which the bridge unwraps.
protocol CtyCodableOptional {
  /// The type of the wrapped value.
  static var ctyCodableWrappedType: Any.Type { get }
}

extension Optional: CtyCodableOptional {
  static var ctyCodableWrappedType: Any.Type { Wrapped.self }
}

/// An encodable optional.
protocol CtyCodableEncodableOptional {
  /// The wrapped value, or `nil`.
  var ctyCodableWrapped: (any Encodable)? { get }
}

extension Optional: CtyCodableEncodableOptional where Wrapped: Encodable {
  var ctyCodableWrapped: (any Encodable)? { self }
}

/// A dictionary, which the bridge treats as a map or an object.
protocol CtyCodableDictionary {
  /// The key type.
  static var ctyCodableKeyType: Any.Type { get }
}

extension Dictionary: CtyCodableDictionary {
  static var ctyCodableKeyType: Any.Type { Key.self }
}

extension CtyCodableDictionary {
  /// Whether the keys are strings, as the bridge requires of a dictionary.
  static var ctyCodableHasStringKeys: Bool { ctyCodableKeyType == String.self }
}

/// A set, whose implied cty type is a set type.
protocol CtyCodableSet {}

extension Set: CtyCodableSet {}

/// The name of a Swift type in an error message.
func ctyCodableTypeName(_ type: Any.Type) -> String {
  String(describing: type)
}

extension CtyValue: Codable {
  /// Encodes the value. Only ``CtyValueEncoder`` can encode a value, and it
  /// passes the value through to the result, converted to the type that
  /// the result needs at its place.
  public func encode(to encoder: any Encoder) throws {
    throw EncodingError.invalidValue(
      self,
      EncodingError.Context(
        codingPath: encoder.codingPath,
        debugDescription: "only CtyValueEncoder can encode a CtyValue"))
  }

  /// Decodes a value. Only ``CtyValueDecoder`` can decode a value, and it
  /// gives the value at that place as it is, even if it is unknown.
  public init(from decoder: any Decoder) throws {
    guard let decoder = decoder as? CtyCodableValueDecoder else {
      throw DecodingError.typeMismatch(
        CtyValue.self,
        DecodingError.Context(
          codingPath: decoder.codingPath,
          debugDescription: "only CtyValueDecoder can decode a CtyValue"))
    }
    self = decoder.value
  }
}
