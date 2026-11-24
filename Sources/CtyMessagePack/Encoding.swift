// The encoder does not recurse into the elements of a value. It keeps a
// stack of the work left on the heap.

import Cty

extension MessagePack {
  /// The work left to encode a value.
  private enum EncodingTask {
    /// Encode a value as a type.
    case value(CtyValue, CtyType)
    /// Write a string, such as a key of a map.
    case string(String)
    /// Add a step to the path.
    case enter(CtyPathStep)
    /// Remove the last step from the path.
    case leave
  }

  /// Writes the MessagePack of a value that conforms to the type.
  static func encode(
    _ value: CtyValue, _ type: CtyType, path: CtyPath, _ writer: inout MessagePackWriter
  ) throws(CtyPathError) {
    var steps = Array(path)
    // The tasks are in reverse order: the last one runs first.
    var tasks: [EncodingTask] = [.value(value, type)]
    while let task = tasks.popLast() {
      let value: CtyValue
      let type: CtyType
      switch task {
      case .value(let v, let t):
        value = v
        type = t
      case .string(let string):
        writer.encodeString(string)
        continue
      case .enter(let step):
        steps.append(step)
        continue
      case .leave:
        steps.removeLast()
        continue
      }

      if value.isMarked {
        throw CtyPathError(
          path: CtyPath(steps), message: "value has marks, so it cannot be serialized")
      }

      // To decode as the dynamic type, the encoding must keep the
      // real type.
      if type == .dynamic && value.type != .dynamic {
        let typeJSON: [UInt8]
        do {
          typeJSON = try encodeTypeJSON(value.type)
        } catch {
          throw CtyPathError(path: CtyPath(steps), message: "failed to serialize type: \(error)")
        }
        writer.encodeArrayLength(2)
        writer.encodeBytes(typeJSON)
        tasks.append(.value(value, value.type))
        continue
      }

      if !value.isKnown {
        encodeUnknownValue(value.range, &writer)
        continue
      }
      if value.isNull {
        writer.encodeNil()
        continue
      }

      switch type.kind {
      case .string:
        writer.encodeString(value.stringValue)
      case .number:
        if value == .positiveInfinity {
          writer.encodeFloat64(.infinity)
        } else if value == .negativeInfinity {
          writer.encodeFloat64(-.infinity)
        } else if let int = value.exactInt64Value {
          writer.encodeInt(int)
        } else if let double = value.exactFractionalDoubleValue {
          writer.encodeFloat64(double)
        } else {
          writer.encodeString(value.decimalString)
        }
      case .bool:
        writer.encodeBool(value.boolValue)
      case .list(let elementType), .set(let elementType):
        let elements = Array(value.elements)
        writer.encodeArrayLength(elements.count)
        for element in elements.reversed() {
          tasks += [.leave, .value(element.value, elementType), .enter(.index(element.key))]
        }
      case .tuple(let elementTypes):
        let elements = Array(value.elements)
        writer.encodeArrayLength(elements.count)
        for (element, elementType) in zip(elements, elementTypes).reversed() {
          tasks += [.leave, .value(element.value, elementType), .enter(.index(element.key))]
        }
      case .map(let elementType):
        let elements = Array(value.elements)
        writer.encodeMapLength(elements.count)
        for element in elements.reversed() {
          tasks += [
            .leave, .value(element.value, elementType), .string(element.key.stringValue),
            .enter(.index(element.key)),
          ]
        }
      case .object(let object):
        writer.encodeMapLength(object.attributeNames.count)
        for (name, attributeType) in object.sortedAttributes.reversed() {
          tasks += [
            .leave, .value(value.attribute(named: name), attributeType), .string(name),
            .enter(.attribute(name)),
          ]
        }
      case .capsule:
        throw CtyPathError(
          path: CtyPath(steps), message: "capsule types not supported for msgpack encoding")
      case .dynamic:
        // The dynamic type was handled above.
        throw CtyPathError(
          path: CtyPath(steps), message: "cannot msgpack-serialize \(type.friendlyName)")
      }
    }
  }
}
