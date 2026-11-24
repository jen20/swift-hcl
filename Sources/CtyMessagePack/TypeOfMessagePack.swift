// This does not recurse into arrays and maps. It keeps a stack of the open
// arrays and maps on the heap.

import Cty

extension CtyType {
  /// The type that the structure of MessagePack implies, for MessagePack
  /// that comes with no cty type.
  ///
  /// - Strings, numbers and booleans have the primitive types.
  /// - A map is an object, with an attribute for each key.
  /// - An array is a tuple, with an element type for each element.
  /// - Nil and unknown values (extensions) have the dynamic type,
  ///   because they carry no type.
  ///
  /// - Throws: An error if the bytes are not one MessagePack value.
  public static func implied(
    byMessagePack bytes: some Collection<UInt8>
  ) throws(CtyError) -> CtyType {
    var reader = MessagePackReader(Array(bytes))
    let type = try MessagePack.impliedType(&reader)
    if !reader.isAtEnd {
      throw CtyError("extra bytes after msgpack value")
    }
    return type
  }
}

extension MessagePack {
  /// An array or a map whose element types are not all known yet.
  private struct ImpliedFrame {
    /// The key of the next value, or `nil` in an array.
    var key: String?
    /// The number of values that the reader did not read yet.
    var remaining: Int
    /// The position of the first type in the stack of types.
    let start: Int
  }

  fileprivate static func impliedType(_ reader: inout MessagePackReader) throws(CtyError) -> CtyType
  {
    var stack: [ImpliedFrame] = []
    var types = ElementStack<(key: String, type: CtyType)>()
    while true {
      var type: CtyType
      let code = try reader.peekCode()
      switch code {
      case _ where code == MessagePackCode.nil || MessagePackCode.isExt(code):
        try reader.skip()
        type = .dynamic
      case MessagePackCode.true, MessagePackCode.false:
        _ = try reader.decodeBool()
        type = .bool
      case _ where MessagePackCode.isFixedNum(code):
        _ = try reader.decodeInt64()
        type = .number
      case MessagePackCode.int8, MessagePackCode.int16, MessagePackCode.int32,
        MessagePackCode.int64:
        _ = try reader.decodeInt64()
        type = .number
      case MessagePackCode.uint8, MessagePackCode.uint16, MessagePackCode.uint32,
        MessagePackCode.uint64:
        _ = try reader.decodeUint64()
        type = .number
      case MessagePackCode.float, MessagePackCode.double:
        _ = try reader.decodeFloat64()
        type = .number
      case _ where MessagePackCode.isString(code):
        _ = try reader.decodeStringBytes()
        type = .string
      case _
      where MessagePackCode.isFixedMap(code) || code == MessagePackCode.map16
        || code == MessagePackCode.map32:
        let length = try reader.decodeMapLength() ?? 0
        if length == 0 {
          type = .emptyObject
        } else {
          let key = try reader.decodeString()
          stack.append(ImpliedFrame(key: key, remaining: length, start: types.end))
          continue
        }
      case _
      where MessagePackCode.isFixedArray(code) || code == MessagePackCode.array16
        || code == MessagePackCode.array32:
        let length = try reader.decodeArrayLength() ?? 0
        if length == 0 {
          type = .emptyTuple
        } else {
          stack.append(ImpliedFrame(key: nil, remaining: length, start: types.end))
          continue
        }
      default:
        throw CtyError("unsupported msgpack code 0x\(String(code, radix: 16))")
      }

      // Give the type to the open arrays and maps, and close each one that
      // has all its element types.
      while var frame = stack.popLast() {
        types.append((key: frame.key ?? "", type: type))
        frame.remaining -= 1
        if frame.remaining > 0 {
          if frame.key != nil { frame.key = try reader.decodeString() }
          stack.append(frame)
          break
        }
        let elements = types.removeElements(from: frame.start)
        type =
          if frame.key == nil {
            .tuple(elements.map(\.type))
          } else {
            .object(Dictionary(elements.map { ($0.key, $0.type) }, uniquingKeysWith: { $1 }))
          }
      }
      if stack.isEmpty { return type }
    }
  }
}
