extension CtyValue {
  /// The JSON form of the value, which ``init(json:as:)`` decodes with the
  /// same type.
  ///
  /// The cty type system is larger than the JSON type system, so a value
  /// loses its type in JSON unless the same type is given to encode and to
  /// decode it. In a place where the type is ``CtyType/dynamic``, the JSON is
  /// an object with the value and its type, so that decoding can get back the
  /// structure of the value.
  ///
  /// If the value does not conform to the type, the method converts the
  /// value to the type first. Then the value must be known and have no marks
  /// at any depth, and its numbers must be finite.
  ///
  /// A capsule value can be encoded if its encapsulated value is
  /// `Encodable`: it is encoded with Foundation `JSONEncoder`. Decoding then
  /// makes a new value, so the identity of the capsule value is lost. A
  /// capsule type has no JSON form, so a capsule value cannot be in a
  /// place where the type is ``CtyType/dynamic``.
  ///
  /// - Parameter type: The type to encode the value as, or `nil` for the
  ///   type of the value.
  /// - Throws: A ``CtyPathError`` with the path of the part of the value
  ///   that cannot be encoded, or the error of the conversion.
  public func jsonEncoded(as type: CtyType? = nil) throws -> [UInt8] {
    let type = type ?? self.type
    var value = self
    if !value.type.conformanceErrors(to: type).isEmpty {
      value = try converted(to: type)
    }
    // From here, the value conforms to the type.
    return try CtyJSON.encode(value, type)
  }

  /// The value that the JSON describes, with the type that its structure
  /// implies, as ``CtyType/implied(byJSON:)`` gives it.
  ///
  /// The data is the same as in the value that was encoded, but the type can
  /// differ: a list becomes a tuple, and a map becomes an object.
  ///
  /// - Throws: ``CtyError`` or ``CtyPathError`` if the JSON is not valid.
  public init(json: some Collection<UInt8>) throws {
    let bytes = Array(json)
    try self.init(json: bytes, as: .implied(byJSON: bytes))
  }

  /// The value of the given type that the JSON describes.
  ///
  /// The initializer converts JSON values where it can, so that the result
  /// conforms to the type even if the JSON types are not exactly right:
  /// for example, a JSON string can give a number. Text after the first
  /// JSON value is ignored.
  ///
  /// A list, map or set with the element type ``CtyType/dynamic``
  /// must get elements of one type, or the initializer throws.
  ///
  /// - Throws: A ``CtyPathError`` with the path of the part of the JSON
  ///   that cannot be decoded.
  public init(json: some Collection<UInt8>, as type: CtyType) throws {
    let text = JSONText(Array(json))
    self = try CtyJSON.decode(text, in: 0..<text.bytes.count, as: type)
  }
}
