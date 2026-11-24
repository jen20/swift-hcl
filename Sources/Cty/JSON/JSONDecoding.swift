import Foundation

extension CtyJSON {
  /// Decodes the value in a range of the JSON text. It uses a stack, not
  /// recursion.
  static func decode(_ text: JSONText, in range: Range<Int>, as type: CtyType) throws
    -> CtyValue
  {
    var decoder = ValueReader(text: text)
    return try decoder.run(range, type)
  }
}

/// The state of one decode: the text, the path and the stack of frames.
private struct ValueReader {
  let text: JSONText
  var path = CtyPath()
  /// The containers that are being decoded, innermost last.
  var frames: [Frame] = []
  /// The elements of the open lists, sets and tuples, and the members of the
  /// open maps and objects.
  var elements = ElementStack<(name: String, value: CtyValue)>()
  /// The length of the path at the root of the innermost dynamically-typed
  /// value, or 0 outside one.
  var floor = 0

  init(text: JSONText) {
    self.text = text
  }

  /// A container, or a dynamically-typed value, that is being decoded.
  enum Frame {
    case list(Sequence, isSet: Bool)
    case tuple(Sequence, [CtyType])
    case map(Members)
    case object(Members, [String: CtyType])
    case dynamic(floor: Int)
  }

  /// A list, set or tuple that is being decoded.
  struct Sequence {
    var decoder: JSONReader
    /// The length of the path outside the value.
    let base: Int
    /// The floor of the dynamically-typed value that the value is in.
    let floor: Int
    let elementType: CtyType
    /// The position of the first element in the stack of elements.
    let start: Int
  }

  /// A map or object that is being decoded.
  struct Members {
    var decoder: JSONReader
    let base: Int
    let elementType: CtyType
    /// The position of the first member in the stack of elements.
    let start: Int
    /// The name of the member whose value is being decoded.
    var pending = ""
    /// The step of the last attribute of an object, if any.
    var lastStep: CtyPathStep? = nil
  }

  /// The result of beginning to decode a value.
  enum Begin {
    /// The whole value.
    case value(CtyValue)
    /// The frame of the value is on the stack.
    case pushed
    /// The value is the value of another range of the text.
    case decode(Range<Int>, CtyType)
  }

  /// The result of reading on in a frame.
  enum Advance {
    /// The frame is finished, with its value.
    case finished(CtyValue)
    /// The frame needs the value of an element.
    case element(Range<Int>, CtyType, Frame)
  }

  mutating func run(_ range: Range<Int>, _ type: CtyType) throws -> CtyValue {
    var result = try begin(range, type)
    while let frame = frames.popLast() {
      if let value = result {
        switch frame {
        case .dynamic(let outerFloor):
          floor = outerFloor
          continue  // result is the value of the frame
        case .list, .tuple: elements.append((name: "", value: value))
        case .map(let members), .object(let members, _):
          elements.append((name: members.pending, value: value))
        }
      }
      switch try advance(frame) {
      case .finished(let value):
        result = value
      case .element(let range, let type, let frame):
        frames.append(frame)
        result = try begin(range, type)
      }
    }
    return result!
  }

  /// Begins to decode a value. It returns the value, or nil if it pushed
  /// a frame for it.
  private mutating func begin(_ range: Range<Int>, _ type: CtyType) throws -> CtyValue? {
    var (range, type) = (range, type)
    while true {
      switch try beginOne(range, type) {
      case .value(let value): return value
      case .pushed: return nil
      case .decode(let next, let nextType): (range, type) = (next, nextType)
      }
    }
  }

  // MARK: Starting a value

  private mutating func beginOne(_ range: Range<Int>, _ type: CtyType) throws -> Begin {
    var decoder = JSONReader(text, range: range)
    let token: JSONToken
    do {
      token = try decoder.token()
    } catch {
      throw CtyPathError(path: path, error)
    }

    if token == .null {
      return .value(.null(type))
    }

    if type == .dynamic {
      return try beginDynamic(range)
    }

    let frame: Frame
    switch type.storage {
    case .primitive:
      return .value(try decodePrimitive(token, type))
    case .list(let node), .set(let node):
      var sequence = Sequence(
        decoder: JSONReader(text, range: range), base: path.count, floor: floor,
        elementType: node.types[0], start: elements.end)
      try requireDelim(&sequence.decoder, .beginArray, "[")
      frame = .list(sequence, isSet: type.isSetType)
    case .tuple(let node):
      var sequence = Sequence(
        decoder: JSONReader(text, range: range), base: path.count, floor: floor,
        elementType: .dynamic, start: elements.end)
      try requireDelim(&sequence.decoder, .beginArray, "[")
      frame = .tuple(sequence, node.types)
    case .map(let node):
      var members = Members(
        decoder: JSONReader(text, range: range), base: path.count, elementType: node.types[0],
        start: elements.end)
      try requireDelim(&members.decoder, .beginObject, "{")
      frame = .map(members)
    case .object:
      var members = Members(
        decoder: JSONReader(text, range: range), base: path.count,
        elementType: .dynamic, start: elements.end)
      try requireDelim(&members.decoder, .beginObject, "{")
      frame = .object(members, type.attributeTypes)
    case .capsule(let node):
      return .value(try decodeCapsule(range, type, node))
    case .dynamic:
      preconditionFailure("unreachable")
    }
    frames.append(frame)
    return .pushed
  }

  private func decodePrimitive(_ token: JSONToken, _ type: CtyType) throws -> CtyValue {
    switch type {
    case .bool:
      switch token {
      case .bool(let value):
        return .bool(value)
      case .string(let value):
        do {
          return try CtyValue.string(value).converted(to: type)
        } catch {
          throw CtyPathError(path: path, error)
        }
      default:
        throw CtyPathError(path: path, message: "bool is required")
      }
    case .number:
      switch token {
      case .number(let text), .string(let text):
        do {
          return try .number(parsing: text)
        } catch {
          throw CtyPathError(path: path, error)
        }
      default:
        throw CtyPathError(path: path, message: "number is required")
      }
    default:
      switch token {
      case .string(let value):
        return .string(value)
      case .number(let text):
        return .string(text)
      case .bool(let value):
        do {
          return try CtyValue.bool(value).converted(to: type)
        } catch {
          throw CtyPathError(path: path, error)
        }
      default:
        throw CtyPathError(path: path, message: "string is required")
      }
    }
  }

  private func decodeCapsule(_ range: Range<Int>, _ type: CtyType, _ node: CapsuleTypeNode)
    throws -> CtyValue
  {
    guard let decodable = node.nativeType as? any Decodable.Type else {
      throw CtyPathError(
        path: path,
        message: "cannot decode a capsule of \(node.nativeType), because it is not Decodable")
    }
    let decoded: any Decodable
    do {
      decoded = try JSONDecoder().decode(decodable, from: Data(text.bytes[range]))
    } catch {
      throw CtyPathError(path: path, error)
    }
    guard let native = node.asNative(decoded) else {
      preconditionFailure("decoded value is not of the native type")
    }
    return .capsule(type, native)
  }

  private func requireDelim(
    _ decoder: inout JSONReader, _ delimiter: JSONToken, _ character: String
  ) throws {
    let token: JSONToken
    do {
      token = try decoder.token()
    } catch {
      throw CtyPathError(path: path, error)
    }
    if token != delimiter {
      throw CtyPathError(path: path, message: "missing expected \(character)")
    }
  }

  private static func requireObjectKey(_ decoder: inout JSONReader) throws(CtyError) -> String {
    let token = try decoder.token()
    guard case .string(let key) = token else {
      throw CtyError("missing expected object key")
    }
    return key
  }

  // MARK: Containers

  /// Reads on in a frame: to its next element, or to its end.
  private mutating func advance(_ frame: Frame) throws -> Advance {
    switch frame {
    case .list(let sequence, let isSet): try advanceList(sequence, isSet: isSet)
    case .tuple(let sequence, let types): try advanceTuple(sequence, types)
    case .map(let members): try advanceMap(members)
    case .object(let members, let types): try advanceObject(members, types)
    case .dynamic: preconditionFailure("unreachable")
    }
  }

  private mutating func advanceList(_ sequence: Sequence, isSet: Bool) throws -> Advance {
    var sequence = sequence
    path.truncate(to: sequence.base)
    if sequence.decoder.more() {
      let index = elements.end - sequence.start
      path.append(.index(isSet ? .unknown(sequence.elementType) : .number(index)))
      let range: Range<Int>
      do {
        range = try sequence.decoder.readRawValue()
      } catch {
        let kind = isSet ? "set" : "list"
        throw CtyPathError(path: path, message: "failed to read \(kind) value: \(error)")
      }
      return .element(range, sequence.elementType, .list(sequence, isSet: isSet))
    }
    path.truncate(to: sequence.base)
    try requireDelim(&sequence.decoder, .endArray, "]")
    let values = elements.removeElements(from: sequence.start).map(\.value)
    let elementType = CtyValue.elementType(of: values, otherwise: sequence.elementType)
    return .finished(
      try CtyPathError.at(path) {
        try isSet ? .set(of: elementType, values) : .list(of: elementType, values)
      })
  }

  private mutating func advanceTuple(_ sequence: Sequence, _ types: [CtyType]) throws -> Advance {
    var sequence = sequence
    path.truncate(to: sequence.base)
    if sequence.decoder.more() {
      let index = elements.end - sequence.start
      if index >= types.count {
        throw CtyPathError(path: path, message: "too many tuple elements (need \(types.count))")
      }
      path.append(.index(.number(index)))
      let range: Range<Int>
      do {
        range = try sequence.decoder.readRawValue()
      } catch {
        throw CtyPathError(path: path, message: "failed to read tuple value: \(error)")
      }
      return .element(range, types[index], .tuple(sequence, types))
    }
    try requireDelim(&sequence.decoder, .endArray, "]")
    let values = elements.removeElements(from: sequence.start).map(\.value)
    if values.count != types.count {
      // This error has the path of the parent. A tuple at the root of the
      // text or of a dynamically-typed value has no parent, so the error has
      // its own path.
      let count = sequence.base > sequence.floor ? sequence.base - 1 : sequence.base
      throw CtyPathError(
        path: CtyPath(Array(path.steps.prefix(count))),
        message: "not enough tuple elements (need \(types.count))")
    }
    return .finished(values.isEmpty ? .emptyTuple : .tuple(values))
  }

  private mutating func advanceMap(_ members: Members) throws -> Advance {
    var members = members
    path.truncate(to: members.base)
    if members.decoder.more() {
      path.append(.index(.unknown(.string)))
      let key: String
      do {
        key = try Self.requireObjectKey(&members.decoder)
      } catch {
        throw CtyPathError(path: path, message: "failed to read map key: \(error)")
      }
      path.removeLast()
      path.append(.index(.string(key)))
      let range: Range<Int>
      do {
        range = try members.decoder.readRawValue()
      } catch {
        throw CtyPathError(path: path, message: "failed to read map value: \(error)")
      }
      members.pending = key
      return .element(range, members.elementType, .map(members))
    }
    try requireDelim(&members.decoder, .endObject, "}")
    let values = removeMembers(from: members.start)
    let elementType = CtyValue.elementType(
      of: CtyValue.valuesInKeyOrder(values), otherwise: members.elementType)
    return .finished(try CtyPathError.at(path) { try .map(of: elementType, values) })
  }

  private mutating func advanceObject(_ members: Members, _ types: [String: CtyType]) throws
    -> Advance
  {
    var members = members
    path.truncate(to: members.base)
    if members.decoder.more() {
      // The path keeps the step of the last attribute here. Before the
      // first attribute, there is no step.
      if let lastStep = members.lastStep { path.append(lastStep) }
      let key: String
      do {
        key = try Self.requireObjectKey(&members.decoder)
      } catch {
        throw CtyPathError(path: path, message: "failed to read object key: \(error)")
      }
      path.truncate(to: members.base)
      // The key must match a name byte for byte.
      guard let type = types[exactKey: key] else {
        throw CtyPathError(path: path, message: "unsupported attribute \(quoteString(key))")
      }
      members.lastStep = .attribute(key)
      path.append(.attribute(key))
      let range: Range<Int>
      do {
        range = try members.decoder.readRawValue()
      } catch {
        throw CtyPathError(path: path, message: "failed to read object value: \(error)")
      }
      members.pending = key
      return .element(range, type, .object(members, types))
    }
    try requireDelim(&members.decoder, .endObject, "}")
    // Make sure there is a value for every attribute.
    var values = removeMembers(from: members.start)
    for (name, type) in types where values[name] == nil {
      values[name] = .null(type)
    }
    return .finished(values.isEmpty ? .emptyObject : .object(values))
  }

  /// Removes the members of the innermost map or object from the stack. If a
  /// name occurs more than once, its last value stays.
  private mutating func removeMembers(from start: Int) -> [String: CtyValue] {
    Dictionary(
      elements.removeElements(from: start).map { ($0.name, $0.value) },
      uniquingKeysWith: { $1 })
  }

  // MARK: Dynamic values

  private mutating func beginDynamic(_ range: Range<Int>) throws -> Begin {
    var decoder = JSONReader(text, range: range)
    try requireDelim(&decoder, .beginObject, "{")

    var type: CtyType? = nil
    var body: Range<Int>? = nil  // decode the value when the type is known

    while decoder.more() {
      let key: String
      do {
        key = try Self.requireObjectKey(&decoder)
      } catch {
        throw CtyPathError(
          path: path, message: "failed to read dynamic type descriptor key: \(error)")
      }
      let raw: Range<Int>
      do {
        raw = try decoder.readRawValue()
      } catch {
        throw CtyPathError(
          path: path, message: "failed to read dynamic type descriptor value: \(error)")
      }
      switch key {
      case "type":
        do {
          type = try CtyType.decodeJSON(text, range: raw)
        } catch {
          throw CtyPathError(
            path: path, message: "failed to decode type for dynamic value: \(error)")
        }
      case "value":
        body = raw
      default:
        throw CtyPathError(
          path: path, message: "invalid key \(quoteString(key)) in dynamically-typed value")
      }
    }

    try requireDelim(&decoder, .endObject, "}")

    guard let type else {
      throw CtyPathError(path: path, message: "missing type in dynamically-typed value")
    }
    guard let body else {
      throw CtyPathError(path: path, message: "missing value in dynamically-typed value")
    }

    // The value decodes with this path. The floor marks the root of the
    // value, where some errors have a different path.
    frames.append(.dynamic(floor: floor))
    floor = path.count
    return .decode(body, type)
  }
}
