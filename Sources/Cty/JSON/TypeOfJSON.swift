extension CtyType {
  /// The type that the structure of the JSON implies. This is the type
  /// that decoding arbitrary JSON uses when no type is given.
  ///
  /// A JSON string, number or bool gives the primitive type of the same
  /// kind. A JSON object gives an object type, with an attribute for each
  /// key and the type of its value. A JSON array gives a tuple type, with
  /// the types of its elements. A JSON null gives
  /// ``CtyType/dynamic``, so the caller must be ready for it. A
  /// caller that does not want dynamic types should give its own type to
  /// ``CtyValue/init(json:as:)`` instead.
  ///
  /// An object can have the same key more than once only if each value
  /// has the same type.
  ///
  /// - Throws: ``CtyError`` if the JSON is not valid.
  public static func implied(byJSON json: some Collection<UInt8>) throws(CtyError) -> CtyType {
    var decoder = JSONReader(JSONText(Array(json)))
    let type = try CtyJSON.impliedType(&decoder)
    if decoder.more() {
      throw CtyError("extraneous data after JSON object")
    }
    return type
  }
}

extension CtyJSON {
  /// An object or array whose type is being found.
  private struct ImpliedFrame {
    /// The name of the attribute whose value is next, or `nil` in an array.
    var pending: String?
    /// The position of the first type in the stack of types.
    let start: Int
  }

  /// The type of the next value of the decoder. It uses a stack, not
  /// recursion.
  fileprivate static func impliedType(_ decoder: inout JSONReader) throws(CtyError) -> CtyType {
    var frames: [ImpliedFrame] = []
    var types = ElementStack<(name: String, type: CtyType)>()
    var token = try decoder.token()
    while true {
      // Find the type of the value that starts with the token, or open
      // its frame.
      var type: CtyType
      switch token {
      case .null: type = .dynamic
      case .bool: type = .bool
      case .number: type = .number
      case .string: type = .string
      case .beginObject:
        let next = try decoder.token()
        if next == .endObject {
          type = .emptyObject
        } else {
          guard case .string(let key) = next else {
            throw CtyError("expected string but found \(next)")
          }
          frames.append(ImpliedFrame(pending: key, start: types.end))
          token = try decoder.token()
          continue
        }
      case .beginArray:
        let next = try decoder.token()
        if next == .endArray {
          type = .emptyTuple
        } else {
          frames.append(ImpliedFrame(pending: nil, start: types.end))
          token = next
          continue
        }
      case .endObject, .endArray:
        throw CtyError("unexpected token \(token)")
      }

      // Give the type to the frames that it finishes.
      while var frame = frames.popLast() {
        types.append((name: frame.pending ?? "", type: type))
        let next = try decoder.token()
        if frame.pending == nil {
          if next == .endArray {
            type = .tuple(types.removeElements(from: frame.start).map(\.type))
            continue
          }
          token = next
        } else {
          if next == .endObject {
            type = .object(try attributes(types.removeElements(from: frame.start)))
            continue
          }
          guard case .string(let key) = next else {
            throw CtyError("expected string but found \(next)")
          }
          frame.pending = key
          token = try decoder.token()
        }
        frames.append(frame)
        break
      }
      if frames.isEmpty { return type }
    }
  }

  /// The types by name. The same name can occur more than once if each value
  /// has the same type.
  private static func attributes(_ members: [(name: String, type: CtyType)]) throws(CtyError)
    -> [String: CtyType]
  {
    var result: [String: CtyType] = [:]
    for (name, type) in members {
      if let existing = result.updateValue(type, forKey: name), existing != type {
        throw CtyError("duplicate \(quoteString(name)) property in JSON object")
      }
    }
    return result
  }
}
