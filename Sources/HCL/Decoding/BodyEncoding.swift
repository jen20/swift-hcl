// The factories of ``HCLCodableField`` record how each field encodes: an
// attribute as a cty value, a block field as the values of its blocks, a
// label as a string, and a remaining body field as the content that it holds. This
// module cannot write tokens, so encoding gives the content of each body as
// cty values, and the `HCLWrite` module writes them.
//
// The bodies are in a flat list, and a list of the block values that
// encoding must still visit replaces recursion, so that a deeply nested
// value does not overflow the stack.

import Cty

/// An error that an encoder in `HCLWrite` throws.
public struct HCLEncodingError: Error, CustomStringConvertible {
  /// What is wrong with a field.
  public enum Reason: Sendable {
    /// Another field uses the name in the same body. The names of a
    /// remaining body field count too.
    case duplicateName

    /// The name of the attribute is not a valid identifier.
    case invalidAttributeName

    /// The type name of the block is not a valid identifier.
    case invalidBlockTypeName

    /// The value does not encode, or the native syntax has no literal for
    /// it: it is unknown or marked, a capsule, or an infinity.
    case invalidValue(any Error)
  }

  /// The name of the Swift type with the field.
  public var typeName: String

  /// The name of the attribute, or the type name of the block.
  public var name: String

  /// What is wrong.
  public var reason: Reason

  /// The error of a value that does not encode, or `nil` for another reason.
  public var underlyingError: (any Error)? {
    if case .invalidValue(let error) = reason { error } else { nil }
  }

  package init(_ type: Any.Type, name: String, _ reason: Reason) {
    typeName = String(reflecting: type)
    self.name = name
    self.reason = reason
  }

  /// A message that names the field and the type.
  public var description: String {
    let detail =
      switch reason {
      case .duplicateName: "another field uses the name in the body"
      case .invalidAttributeName: "the name is not a valid attribute name"
      case .invalidBlockTypeName: "the name is not a valid block type name"
      case .invalidValue(let error): "\(error)"
      }
    return "cannot encode \"\(name)\" of \(typeName): \(detail)"
  }
}

extension HCLTyped {
  /// Checks each part of a value before the writer reads it as a literal.
  package static func validateLiteral(_ value: CtyValue) throws(CtyPathError) {
    try value.walk { path, part throws(CtyPathError) in
      if part.isMarked {
        throw CtyPathError(path: path, message: "cannot write a marked value as an HCL literal")
      }
      if !part.isKnown {
        throw CtyPathError(path: path, message: "cannot write an unknown value as an HCL literal")
      }
      if part.isNull { return .skipChildren }
      if part.type.isCapsuleType {
        throw CtyPathError(path: path, message: "cannot write a capsule as an HCL literal")
      }
      if part.type == .number && part.bigFloatValue.isInfinite {
        throw CtyPathError(path: path, message: "cannot write infinity as an HCL literal")
      }
      return .visitChildren
    }
  }

  /// The content that a value encodes into.
  package struct EncodedContent {
    /// An item of a body, in the order of the fields.
    package enum Item {
      case attribute(name: String, value: CtyValue)
      /// The blocks of one block field, which can be none.
      case blocks([Block])
    }

    /// A block, whose body is in ``bodies``.
    package struct Block {
      package var type: String
      package var labels: [String]
      /// The index of the body of the block in ``bodies``.
      package var body: Int
    }

    /// The items of each body. The first body is that of the value.
    package var bodies: [[Item]]
    /// The labels of the value, from its label fields.
    package var labels: [String]
  }

  /// What the fields write while one value encodes: the items of its
  /// body, and the block values whose bodies encoding must still fill.
  struct ContentEncoder {
    fileprivate var items: [EncodedContent.Item] = []
    fileprivate var pending: [(value: any HCLCodable, body: Int)] = []
    /// The number of bodies so far, which gives the index of a new body.
    fileprivate var bodyCount = 1
    /// The names of the attributes and block types in the body so far.
    fileprivate var names: Set<String> = []

    /// Writes an attribute of the type.
    mutating func attribute(
      _ name: String, _ value: CtyValue, of type: Any.Type
    ) throws(HCLEncodingError) {
      guard HCLSyntax.isValidIdentifier(name) else {
        throw HCLEncodingError(type, name: name, .invalidAttributeName)
      }
      try claim(name, of: type)
      do {
        try HCLTyped.validateLiteral(value)
      } catch {
        throw HCLEncodingError(type, name: name, .invalidValue(error))
      }
      items.append(.attribute(name: name, value: value))
    }

    /// Writes the blocks of a block field of the type, with empty bodies to
    /// fill later. No blocks write nothing, and claim no name.
    mutating func blocks(
      _ blockType: String, _ values: [any HCLCodable], of type: Any.Type
    ) throws(HCLEncodingError) {
      if !values.isEmpty {
        guard HCLSyntax.isValidIdentifier(blockType) else {
          throw HCLEncodingError(type, name: blockType, .invalidBlockTypeName)
        }
        try claim(blockType, of: type)
      }
      var blocks: [EncodedContent.Block] = []
      for value in values {
        blocks.append(
          EncodedContent.Block(type: blockType, labels: labels(of: value), body: bodyCount))
        pending.append((value, bodyCount))
        bodyCount += 1
      }
      items.append(.blocks(blocks))
    }

    private mutating func claim(_ name: String, of type: Any.Type) throws(HCLEncodingError) {
      guard names.insert(name).inserted else {
        throw HCLEncodingError(type, name: name, .duplicateName)
      }
    }
  }

  /// The content of the value and of the blocks that it contains.
  ///
  /// - Throws: An ``HCLEncodingError`` if the value of an attribute does not
  ///   convert to the cty type that `CtyType.implied(by:)` gives for its
  ///   Swift type, or if two fields write the same name into one body.
  package static func encodedContent<T: HCLCodable>(
    of value: T
  ) throws(HCLEncodingError) -> EncodedContent {
    var bodies: [[EncodedContent.Item]] = [[]]
    var encoder = ContentEncoder()
    var pending: [(value: any HCLCodable, body: Int)] = [(value, 0)]
    while let (value, body) = pending.popLast() {
      encoder.items = []
      encoder.pending = []
      encoder.names = []
      try encodeFields(of: value, into: &encoder)
      bodies.append(contentsOf: repeatElement([], count: encoder.bodyCount - bodies.count))
      bodies[body] = encoder.items
      pending.append(contentsOf: encoder.pending)
    }
    return EncodedContent(bodies: bodies, labels: labels(of: value))
  }

  private static func encodeFields<T: HCLCodable>(
    of value: T, into encoder: inout ContentEncoder
  ) throws(HCLEncodingError) {
    try validFieldModel(for: T.self).encode(value, into: &encoder)
  }

  /// The labels of the value, from its label fields in order.
  private static func labels<T: HCLCodable>(of value: T) -> [String] {
    validFieldModel(for: T.self).labels(of: value)
  }

  /// The cty value of a Swift value, with the type that
  /// `CtyType.implied(by:)` gives for `V`.
  static func encodedValue<V: Codable>(_ value: V) throws -> CtyValue {
    try CtyValueEncoder().encode(value, as: CtyType.implied(by: V.self))
  }
}

extension HCLTyped.FieldModel {
  /// Writes the fields of the value, in order.
  func encode(
    _ value: Root, into encoder: inout HCLTyped.ContentEncoder
  ) throws(HCLEncodingError) {
    for field in fields {
      let start = encoder.items.endIndex
      try field.encode?(value, &encoder)
      // Decoding consumes declared attributes before it decodes the
      // remaining body, even when their optional Swift properties started out nil.
      if field.kind == .remainingBody {
        for case .attribute(let name, _) in encoder.items[start...]
        where index.attributes[name] != nil {
          throw HCLEncodingError(Root.self, name: name, .duplicateName)
        }
      }
    }
  }

  /// The labels of the value, from its label fields in order.
  func labels(of value: Root) -> [String] {
    index.labels.compactMap { fields[$0.index].label?(value) }
  }
}
