import Cty

/// The MessagePack encoding of cty values.
///
/// If the same type is given to encode and to decode a value, the value
/// round-trips without loss. Capsule types are not supported.
///
/// An unknown value is a MessagePack extension of type zero, or of type
/// `0x0c` if it has refinements.
enum MessagePack {}

extension CtyValue {
  /// The MessagePack of the value, which ``init(messagePack:as:)`` decodes
  /// with the same type.
  ///
  /// If the value does not conform to the type, the method converts it to
  /// the type first.
  ///
  /// An unknown value is an extension that only ``init(messagePack:as:)`` and
  /// other cty implementations understand, so do not encode unknown values for other
  /// MessagePack decoders.
  ///
  /// - Parameter type: The type to encode the value as, or `nil` for the
  ///   type of the value.
  /// - Throws: An error at the path of the part that cannot be encoded: a
  ///   marked value, a capsule, or a value that does not convert to the
  ///   type.
  public func messagePackEncoded(as type: CtyType? = nil) throws(CtyPathError) -> [UInt8] {
    let type = type ?? self.type
    var value = self
    if !value.type.conformanceErrors(to: type).isEmpty {
      do {
        value = try converted(to: type)
      } catch {
        throw CtyPathError(path: [], error)
      }
    }

    // From here on, the value conforms to the type.
    var writer = MessagePackWriter()
    try MessagePack.encode(value, type, path: [], &writer)
    return writer.bytes
  }

  /// The value of the type that the MessagePack describes, as
  /// ``messagePackEncoded(as:)`` gives it.
  ///
  /// The errors are for the person who wrote the MessagePack, in the terms
  /// of the cty type system.
  ///
  /// - Throws: An error at the path of the part that does not decode as
  ///   the type.
  public init(
    messagePack bytes: some Collection<UInt8>, as type: CtyType
  ) throws(CtyPathError) {
    var reader = MessagePackReader(Array(bytes))
    self = try MessagePack.decode(&reader, as: type, path: [])
  }
}
