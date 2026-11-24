extension CtyType: Codable {
  /// Encodes the type in the form that ``jsonEncoded()`` gives, so a
  /// `JSONEncoder` and other implementations of cty agree.
  ///
  /// The encoder calls itself for each level of the type. For a type of any
  /// depth, use ``jsonEncoded()``.
  ///
  /// - Throws: `EncodingError` for a capsule type, which has no such form.
  public func encode(to encoder: any Encoder) throws {
    func collection(_ kind: String, _ element: CtyType) throws {
      var container = encoder.unkeyedContainer()
      try container.encode(kind)
      try container.encode(element)
    }
    func primitive(_ name: String) throws {
      var container = encoder.singleValueContainer()
      try container.encode(name)
    }
    switch kind {
    case .bool: try primitive("bool")
    case .number: try primitive("number")
    case .string: try primitive("string")
    case .dynamic: try primitive("dynamic")
    case .list(let element): try collection("list", element)
    case .set(let element): try collection("set", element)
    case .map(let element): try collection("map", element)
    case .tuple(let elements):
      var container = encoder.unkeyedContainer()
      try container.encode("tuple")
      try container.encode(elements)
    case .object(let object):
      var container = encoder.unkeyedContainer()
      try container.encode("object")
      try container.encode(object.attributes)
      if !object.optionalAttributes.isEmpty {
        try container.encode(object.optionalAttributes.sortedByUTF8())
      }
    case .capsule(let capsule):
      throw EncodingError.invalidValue(
        self,
        EncodingError.Context(
          codingPath: encoder.codingPath,
          debugDescription: "the capsule type \(capsule.name) cannot be encoded"))
    }
  }

  /// Decodes a type from the form that ``jsonEncoded()`` gives.
  ///
  /// The decoder calls itself for each level of the type. For a type of any
  /// depth, use ``init(json:)``.
  public init(from decoder: any Decoder) throws {
    func corrupted(_ message: String) -> DecodingError {
      .dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: message))
    }
    if let name = try? decoder.singleValueContainer().decode(String.self) {
      switch name {
      case "bool": self = .bool
      case "number": self = .number
      case "string": self = .string
      case "dynamic": self = .dynamic
      default: throw corrupted("\(quoteString(name)) is not the name of a primitive type")
      }
      return
    }
    var container = try decoder.unkeyedContainer()
    switch try container.decode(String.self) {
    case "list": self = .list(try container.decode(CtyType.self))
    case "set": self = .set(try container.decode(CtyType.self))
    case "map": self = .map(try container.decode(CtyType.self))
    case "tuple": self = .tuple(try container.decode([CtyType].self))
    case "object":
      let attributes = try container.decode([String: CtyType].self)
      let optional = container.isAtEnd ? [] : try container.decode(Set<String>.self)
      let names = Set(attributes.keys.map(CtyValue.normalizedString))
      for name in optional where !names.contains(CtyValue.normalizedString(name)) {
        throw corrupted("the optional attribute \(quoteString(name)) is not an attribute")
      }
      self = .object(attributes, optional: optional)
    case let kind:
      throw corrupted("\(quoteString(kind)) is not a kind of type")
    }
    if !container.isAtEnd { throw corrupted("the type has more elements than its kind allows") }
  }
}
