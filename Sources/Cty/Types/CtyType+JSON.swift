extension CtyType {
  /// The JSON form of the type.
  ///
  /// A primitive type is its name in a string, such as `"string"`, and the
  /// dynamic type is `"dynamic"`. A collection type is an array of
  /// its kind and its element type, such as `["list","bool"]`. An object
  /// type is `["object",{...}]` with the attribute types by name, and then
  /// the sorted names of the optional attributes, if it has any. A tuple
  /// type is `["tuple",[...]]` with the element types.
  ///
  /// The empty tuple type is always
  /// `["tuple",[]]`.
  ///
  /// - Throws: ``CtyError`` for a capsule type, which has no JSON form.
  public func jsonEncoded() throws(CtyError) -> [UInt8] {
    var out: [UInt8] = []
    try appendJSON(to: &out)
    return out
  }

  /// Appends the JSON form of the type. It uses a stack, not recursion.
  func appendJSON(to out: inout [UInt8]) throws(CtyError) {
    enum Work {
      case type(CtyType)
      case text(String)
      case name(String)
    }
    var work: [Work] = [.type(self)]
    while let item = work.popLast() {
      switch item {
      case .text(let text):
        out.append(contentsOf: text.utf8)
      case .name(let name):
        jsonAppendQuoted(name, to: &out)
      case .type(let type):
        switch type.storage {
        case .primitive(let primitive):
          switch primitive {
          case .bool: out.append(contentsOf: #""bool""#.utf8)
          case .number: out.append(contentsOf: #""number""#.utf8)
          case .string: out.append(contentsOf: #""string""#.utf8)
          }
        case .dynamic:
          out.append(contentsOf: #""dynamic""#.utf8)
        case .list(let node), .map(let node), .set(let node):
          let kind =
            if case .list = type.storage { "list" } else if case .map = type.storage { "map" } else
            {
              "set"
            }
          out.append(contentsOf: "[\"\(kind)\",".utf8)
          work.append(.text("]"))
          work.append(.type(node.types[0]))
        case .object(let node):
          out.append(contentsOf: #"["object",{"#.utf8)
          var items: [Work] = []
          for (index, name) in node.attributeNames.enumerated() {
            if index > 0 { items.append(.text(",")) }
            items.append(.name(name))
            items.append(.text(":"))
            items.append(.type(node.types[index]))
          }
          items.append(.text("}"))
          if !node.optional.isEmpty {
            var optional: [UInt8] = [UInt8(ascii: ",")]
            optional.append(UInt8(ascii: "["))
            for (index, name) in node.optional.sortedByUTF8().enumerated() {
              if index > 0 { optional.append(UInt8(ascii: ",")) }
              jsonAppendQuoted(name, to: &optional)
            }
            optional.append(UInt8(ascii: "]"))
            items.append(.text(String(decoding: optional, as: UTF8.self)))
          }
          items.append(.text("]"))
          work.append(contentsOf: items.reversed())
        case .tuple(let node):
          out.append(contentsOf: #"["tuple",["#.utf8)
          var items: [Work] = []
          for (index, element) in node.types.enumerated() {
            if index > 0 { items.append(.text(",")) }
            items.append(.type(element))
          }
          items.append(.text("]]"))
          work.append(contentsOf: items.reversed())
        case .capsule:
          throw CtyError("a capsule type has no JSON form: \(type.friendlyName)")
        }
      }
    }
  }

  /// The type that the JSON form describes, as ``jsonEncoded()`` writes it.
  ///
  /// - Throws: ``CtyError`` if the JSON is not valid, or does not describe
  ///   a type.
  public init(json: some Collection<UInt8>) throws(CtyError) {
    let text = JSONText(Array(json))
    self = try CtyType.decodeJSON(text, range: 0..<text.bytes.count)
  }

  /// Decodes a type from a range of a JSON text. It uses a stack, not
  /// recursion.
  static func decodeJSON(_ text: JSONText, range: Range<Int>) throws(CtyError) -> CtyType {
    var frames: [TypeJSONFrame] = [.type(JSONReader(text, range: range), .start)]
    var result: TypeJSONResult? = nil
    var elements = ElementStack<(name: String, type: CtyType)>()
    while !frames.isEmpty {
      let frame = frames.removeLast()
      if let pushed = try frame.step(text: text, result: &result, elements: &elements) {
        frames.append(contentsOf: pushed)
      }
    }
    guard case .type(let type) = result else { preconditionFailure("no type decoded") }
    return type
  }
}

/// The result of a finished frame of the type decoder, for the frame that
/// waits for it.
private enum TypeJSONResult {
  case type(CtyType)
  case attributes([String: CtyType])
  case elements([CtyType])
}

/// One call of a function of the type decoder.
private enum TypeJSONFrame {
  case type(JSONReader, TypeStage)
  /// The attribute types of an object type, which start at a position in the
  /// stack of elements. The pending name is that of the type that is decoded.
  case attributes(JSONReader, start: Int, pending: String?)
  /// The element types of a tuple type.
  case elements(JSONReader, start: Int, isStarted: Bool)

  enum TypeStage {
    case start
    /// The element type of a list, map or set is next.
    case elementType(String)
    /// The attribute types of an object type are next.
    case attributeTypes
    /// The element types of a tuple type are next.
    case tupleTypes
  }

  /// Runs the frame until it finishes, or needs the result of another
  /// frame. It returns the frames to push: itself and the new frame, or
  /// nil when it finishes and sets the result.
  func step(
    text: JSONText, result: inout TypeJSONResult?,
    elements: inout ElementStack<(name: String, type: CtyType)>
  ) throws(CtyError) -> [TypeJSONFrame]? {
    switch self {
    case .type(var decoder, let stage):
      switch stage {
      case .start:
        switch try decoder.token() {
        case .string(let name):
          let type: CtyType
          switch name {
          case "bool": type = .bool
          case "number": type = .number
          case "string": type = .string
          case "dynamic": type = .dynamic
          default: throw CtyError("invalid primitive type name \(quoteString(name))")
          }
          if decoder.more() { throw CtyError("extraneous data after type description") }
          result = .type(type)
          return nil
        case .beginArray:
          guard case .string(let kind) = try decoder.token() else {
            throw CtyError("invalid complex type kind name")
          }
          switch kind {
          case "list", "map", "set":
            let range = try decoder.readRawValue()
            return [
              .type(decoder, .elementType(kind)), .type(JSONReader(text, range: range), .start),
            ]
          case "object":
            let range = try decoder.readRawValue()
            return [
              .type(decoder, .attributeTypes),
              .attributes(JSONReader(text, range: range), start: elements.end, pending: nil),
            ]
          case "tuple":
            let range = try decoder.readRawValue()
            return [
              .type(decoder, .tupleTypes),
              .elements(JSONReader(text, range: range), start: elements.end, isStarted: false),
            ]
          default:
            throw CtyError("invalid complex type kind name")
          }
        case .beginObject:
          throw CtyError("invalid complex type description")
        default:
          throw CtyError("invalid type description")
        }
      case .elementType(let kind):
        guard case .type(let element) = result else { preconditionFailure("no element type") }
        let type: CtyType =
          switch kind {
          case "list": .list(element)
          case "map": .map(element)
          default: .set(element)
          }
        try Self.finishComplex(&decoder)
        result = .type(type)
        return nil
      case .attributeTypes:
        guard case .attributes(let attributes) = result else {
          preconditionFailure("no attribute types")
        }
        var type = CtyType.object(attributes)
        if decoder.more() {
          let range = try decoder.readRawValue()
          let optional = try Self.decodeStrings(text, range: range)
          let names = Set(attributes.keys.map(CtyValue.normalizedString))
          for name in optional where !names.contains(CtyValue.normalizedString(name)) {
            throw CtyError(
              "the optional attribute \(quoteString(CtyValue.normalizedString(name))) is not an attribute of the type"
            )
          }
          type = .object(attributes, optional: Set(optional))
        }
        try Self.finishComplex(&decoder)
        result = .type(type)
        return nil
      case .tupleTypes:
        guard case .elements(let elements) = result else { preconditionFailure("no tuple types") }
        try Self.finishComplex(&decoder)
        result = .type(.tuple(elements))
        return nil
      }

    case .attributes(var decoder, let start, let pending):
      if let pending {
        guard case .type(let type) = result else { preconditionFailure("no attribute type") }
        elements.append((name: pending, type: type))
      } else {
        switch try decoder.token() {
        case .null:
          result = .attributes([:])
          return nil
        case .beginObject:
          break
        case let token:
          throw Self.unexpected(token, wanted: "an object with the attribute types")
        }
      }
      if decoder.more() {
        guard case .string(let name) = try decoder.token() else {
          preconditionFailure("the decoder checked the object")
        }
        let range = try decoder.readRawValue()
        return [
          .attributes(decoder, start: start, pending: name),
          .type(JSONReader(text, range: range), .start),
        ]
      }
      // If a name occurs more than once, its last type stays.
      result = .attributes(
        Dictionary(
          elements.removeElements(from: start).map { ($0.name, $0.type) },
          uniquingKeysWith: { $1 }))
      return nil

    case .elements(var decoder, let start, let isStarted):
      if isStarted {
        guard case .type(let type) = result else { preconditionFailure("no element type") }
        elements.append((name: "", type: type))
      } else {
        switch try decoder.token() {
        case .null:
          result = .elements([])
          return nil
        case .beginArray:
          break
        case let token:
          throw Self.unexpected(token, wanted: "an array with the element types")
        }
      }
      if decoder.more() {
        let range = try decoder.readRawValue()
        return [
          .elements(decoder, start: start, isStarted: true),
          .type(JSONReader(text, range: range), .start),
        ]
      }
      result = .elements(elements.removeElements(from: start).map(\.type))
      return nil
    }
  }

  /// Reads the `]` at the end of a complex type description.
  private static func finishComplex(_ decoder: inout JSONReader) throws(CtyError) {
    let token = try decoder.token()
    if token != .endArray || decoder.more() {
      throw CtyError("unexpected extra data in type description")
    }
  }

  /// Decodes the names of the optional attributes.
  private static func decodeStrings(_ text: JSONText, range: Range<Int>) throws(CtyError)
    -> [String]
  {
    var decoder = JSONReader(text, range: range)
    switch try decoder.token() {
    case .null: return []
    case .beginArray: break
    case let token:
      throw unexpected(token, wanted: "an array with the names of the optional attributes")
    }
    var names: [String] = []
    while decoder.more() {
      switch try decoder.token() {
      case .string(let name): names.append(name)
      case .null: names.append("")
      case let token: throw unexpected(token, wanted: "the name of an optional attribute")
      }
    }
    return names
  }

  static func unexpected(_ token: JSONToken, wanted: String) -> CtyError {
    let kind =
      switch token {
      case .string: "a string"
      case .number: "a number"
      case .bool: "a bool"
      case .beginArray: "an array"
      case .beginObject: "an object"
      case .null, .endArray, .endObject: "null"
      }
    return CtyError("\(wanted) is required, but the JSON has \(kind)")
  }
}
