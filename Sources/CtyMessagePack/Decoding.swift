// The decoder does not recurse into the elements of a value. It keeps a
// stack of the open collections and structures on the heap.

import Cty

extension MessagePack {
  /// A collection or a structure whose elements are being decoded.
  private struct Frame {
    enum Kind {
      case list(CtyType)
      case set(CtyType)
      case map(CtyType)
      case tuple([CtyType])
      case object([String: CtyType])
    }

    var kind: Kind
    /// The number of elements in the encoding.
    var count: Int
    /// The elements of a list, a set or a tuple.
    var elements: [CtyValue] = []
    /// The elements of a map or an object.
    var attributes: [String: CtyValue] = [:]
    /// The number of elements decoded.
    var decoded = 0
    /// The key of the element being decoded, in a map or an object.
    var key = ""
  }

  /// Reads a value of the type.
  static func decode(
    _ reader: inout MessagePackReader, as type: CtyType, path: CtyPath
  ) throws(CtyPathError) -> CtyValue {
    // The path has one step for each open frame, after the steps of `path`.
    var steps = Array(path)
    var stack: [Frame] = []
    var type = type

    func failure(_ message: String) -> CtyPathError {
      CtyPathError(path: CtyPath(steps), message: message)
    }

    while true {
      var result: CtyValue
      decoding: do {
        let peek: UInt8
        do {
          peek = try reader.peekCode()
        } catch {
          throw CtyPathError(path: CtyPath(steps), error)
        }
        if MessagePackCode.isExt(peek) {
          // All extensions are unknown values, since there are no others.
          result = try decodeUnknownValue(&reader, type, path: CtyPath(steps))
          break decoding
        }
        if type == .dynamic {
          let length: Int?
          do {
            length = try reader.decodeArrayLength()
          } catch {
            throw CtyPathError(path: CtyPath(steps), error)
          }
          guard let length else {
            result = .null(.dynamic)
            break decoding
          }
          if length != 2 {
            throw failure("dynamic value array must have exactly two elements")
          }
          do {
            let typeJSON = try reader.decodeBytes() ?? []
            type = try decodeTypeJSON(typeJSON)
          } catch {
            throw CtyPathError(path: CtyPath(steps), error)
          }
          continue
        }
        if peek == MessagePackCode.nil {
          _ = try? reader.readCode()
          result = .null(type)
          break decoding
        }

        let frame: Frame
        switch type.kind {
        case .bool, .number, .string:
          result = try decodePrimitive(&reader, type, failure)
          break decoding
        case .list(let elementType):
          let length = try collectionLength(&reader, failure("a list is required"))
          frame = Frame(kind: .list(elementType), count: length)
        case .set(let elementType):
          let length = try collectionLength(&reader, failure("a set is required"))
          frame = Frame(kind: .set(elementType), count: length)
        case .map(let elementType):
          let length = try mapLength(&reader, failure("a map is required"))
          frame = Frame(kind: .map(elementType), count: length)
        case .tuple(let elementTypes):
          let length = try collectionLength(&reader, failure("a tuple is required"))
          if length != elementTypes.count {
            throw failure("a tuple of length \(elementTypes.count) is required")
          }
          frame = Frame(kind: .tuple(elementTypes), count: length)
        case .object(let object):
          let attributeTypes = object.attributes
          let length = try mapLength(&reader, failure("an object is required"))
          if length != attributeTypes.count {
            throw failure(
              "an object with \(attributeTypes.count) attributes is required (\(length) given)")
          }
          frame = Frame(kind: .object(attributeTypes), count: length)
        case .dynamic, .capsule:
          throw failure("unsupported type \(type.friendlyName)")
        }
        if frame.count == 0 {
          result = try close(frame, failure)
          break decoding
        }
        stack.append(frame)

        // A frame is open: start on its first element.
        steps.append(.index(.zero))
        type = try startElement(&stack[stack.count - 1], &reader, &steps)
        continue
      }

      // Give the result to the open frames, and close each one that has
      // all its elements.
      while !stack.isEmpty {
        let index = stack.count - 1
        switch stack[index].kind {
        case .list, .set, .tuple:
          stack[index].elements.append(result)
        case .map, .object:
          stack[index].attributes[stack[index].key] = result
        }
        stack[index].decoded += 1
        if stack[index].decoded < stack[index].count {
          type = try startElement(&stack[index], &reader, &steps)
          break
        }
        let frame = stack.removeLast()
        steps.removeLast()
        result = try close(frame, failure)
      }
      if stack.isEmpty { return result }
    }
  }

  /// The length of an array that is not nil.
  private static func collectionLength(
    _ reader: inout MessagePackReader, _ failure: @autoclosure () -> CtyPathError
  ) throws(CtyPathError) -> Int {
    do {
      // The caller handles nil before this.
      return try reader.decodeArrayLength() ?? 0
    } catch {
      throw failure()
    }
  }

  /// The length of a map that is not nil.
  private static func mapLength(
    _ reader: inout MessagePackReader, _ failure: @autoclosure () -> CtyPathError
  ) throws(CtyPathError) -> Int {
    do {
      return try reader.decodeMapLength() ?? 0
    } catch {
      throw failure()
    }
  }

  /// Sets the path step for the next element of the frame, reads its key
  /// if it has one, and gives the type of the element.
  private static func startElement(
    _ frame: inout Frame, _ reader: inout MessagePackReader, _ steps: inout [CtyPathStep]
  ) throws(CtyPathError) -> CtyType {
    switch frame.kind {
    case .list(let elementType), .set(let elementType):
      steps[steps.count - 1] = .index(.number(frame.decoded))
      return elementType
    case .tuple(let elementTypes):
      steps[steps.count - 1] = .index(.number(frame.decoded))
      return elementTypes[frame.decoded]
    case .map(let elementType):
      do {
        frame.key = try reader.decodeString()
      } catch {
        throw CtyPathError(path: CtyPath(steps.dropLast()), message: "non-string key in map")
      }
      steps[steps.count - 1] = .index(.string(frame.key))
      return elementType
    case .object(let attributeTypes):
      do {
        frame.key = try reader.decodeString()
      } catch {
        throw CtyPathError(path: CtyPath(steps.dropLast()), message: "all keys must be strings")
      }
      steps[steps.count - 1] = .index(.string(frame.key))
      // The key must match a name byte for byte.
      guard let attributeType = attributeTypes[exactKey: frame.key] else {
        throw CtyPathError(path: CtyPath(steps), message: "unsupported attribute")
      }
      // The number of entries is the number of attributes, so a repeated
      // key means that another attribute is missing.
      if frame.attributes[frame.key] != nil {
        throw CtyPathError(path: CtyPath(steps), message: "duplicate attribute")
      }
      return attributeType
    }
  }

  /// The value of a frame with all its elements.
  private static func close(
    _ frame: Frame, _ failure: (String) -> CtyPathError
  ) throws(CtyPathError) -> CtyValue {
    // Elements of the dynamic type decode with their own types,
    // which must agree.
    do throws(CtyError) {
      switch frame.kind {
      case .list(let type):
        return try .list(of: elementType(type, frame.elements), frame.elements)
      case .set(let type):
        return try .set(of: elementType(type, frame.elements), frame.elements)
      case .map(let type):
        // The first value in key order, for a stable message.
        let values =
          frame.attributes.filter { $0.value.type != .dynamic }
          .min { $0.key < $1.key }.map { [$0.value] } ?? []
        return try .map(of: elementType(type, values), frame.attributes)
      case .tuple:
        return .tuple(frame.elements)
      case .object:
        return .object(frame.attributes)
      }
    } catch {
      throw failure(error.message)
    }
  }

  /// The element type of a collection of the values, decoded with the
  /// element type `type`: the type of the first value that is not of the
  /// dynamic type, or `type` if there is none.
  private static func elementType(_ type: CtyType, _ values: some Sequence<CtyValue>) -> CtyType {
    values.first { $0.type != .dynamic }?.type ?? type
  }

  private static func decodePrimitive(
    _ reader: inout MessagePackReader, _ type: CtyType, _ failure: (String) -> CtyPathError
  ) throws(CtyPathError) -> CtyValue {
    switch type {
    case .bool:
      guard let value = try? reader.decodeBool() else { throw failure("bool is required") }
      return .bool(value)
    case .number:
      // The encoder tries an integer, then a float, if either holds the
      // number exactly, and falls back on text.
      let numberRequired = failure("number is required")
      guard let peek = try? reader.peekCode() else { throw numberRequired }
      switch peek {
      case _ where MessagePackCode.isFixedNum(peek):
        guard let value = try? reader.decodeInt64() else { throw numberRequired }
        return .number(value)
      case MessagePackCode.int8, MessagePackCode.int16, MessagePackCode.int32,
        MessagePackCode.int64:
        guard let value = try? reader.decodeInt64() else { throw numberRequired }
        return .number(value)
      case MessagePackCode.uint8, MessagePackCode.uint16, MessagePackCode.uint32,
        MessagePackCode.uint64:
        guard let value = try? reader.decodeUint64() else { throw numberRequired }
        return .number(value)
      case MessagePackCode.float, MessagePackCode.double:
        // cty has no NaN, so this throws.
        guard let value = try? reader.decodeFloat64(), !value.isNaN else { throw numberRequired }
        return .number(value)
      default:
        guard let text = try? reader.decodeString(),
          let value = try? CtyValue.number(parsing: text)
        else { throw numberRequired }
        return value
      }
    case .string:
      guard let value = try? reader.decodeString() else { throw failure("string is required") }
      return .string(value)
    default:
      // This should never happen.
      preconditionFailure("unsupported primitive type")
    }
  }
}
