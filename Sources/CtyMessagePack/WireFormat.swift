// An encoder and a decoder for the parts of MessagePack that cty uses. Nil
// decodes as zero, false or an empty string, as other implementations of cty
// read it.

import Cty

/// The MessagePack format codes.
enum MessagePackCode {
  static let posFixedNumHigh: UInt8 = 0x7f
  static let negFixedNumLow: UInt8 = 0xe0
  static let `nil`: UInt8 = 0xc0
  static let `false`: UInt8 = 0xc2
  static let `true`: UInt8 = 0xc3
  static let float: UInt8 = 0xca
  static let double: UInt8 = 0xcb
  static let uint8: UInt8 = 0xcc
  static let uint16: UInt8 = 0xcd
  static let uint32: UInt8 = 0xce
  static let uint64: UInt8 = 0xcf
  static let int8: UInt8 = 0xd0
  static let int16: UInt8 = 0xd1
  static let int32: UInt8 = 0xd2
  static let int64: UInt8 = 0xd3
  static let fixedStrLow: UInt8 = 0xa0
  static let fixedStrHigh: UInt8 = 0xbf
  static let str8: UInt8 = 0xd9
  static let str16: UInt8 = 0xda
  static let str32: UInt8 = 0xdb
  static let bin8: UInt8 = 0xc4
  static let bin16: UInt8 = 0xc5
  static let bin32: UInt8 = 0xc6
  static let fixedArrayLow: UInt8 = 0x90
  static let fixedArrayHigh: UInt8 = 0x9f
  static let array16: UInt8 = 0xdc
  static let array32: UInt8 = 0xdd
  static let fixedMapLow: UInt8 = 0x80
  static let fixedMapHigh: UInt8 = 0x8f
  static let map16: UInt8 = 0xde
  static let map32: UInt8 = 0xdf
  static let fixExt1: UInt8 = 0xd4
  static let fixExt2: UInt8 = 0xd5
  static let fixExt4: UInt8 = 0xd6
  static let fixExt8: UInt8 = 0xd7
  static let fixExt16: UInt8 = 0xd8
  static let ext8: UInt8 = 0xc7
  static let ext16: UInt8 = 0xc8
  static let ext32: UInt8 = 0xc9

  static func isFixedNum(_ c: UInt8) -> Bool { c <= posFixedNumHigh || c >= negFixedNumLow }
  static func isFixedMap(_ c: UInt8) -> Bool { c >= fixedMapLow && c <= fixedMapHigh }
  static func isFixedArray(_ c: UInt8) -> Bool { c >= fixedArrayLow && c <= fixedArrayHigh }
  static func isFixedString(_ c: UInt8) -> Bool { c >= fixedStrLow && c <= fixedStrHigh }
  static func isString(_ c: UInt8) -> Bool {
    isFixedString(c) || c == str8 || c == str16 || c == str32
  }
  static func isFixedExt(_ c: UInt8) -> Bool { c >= fixExt1 && c <= fixExt16 }
  static func isExt(_ c: UInt8) -> Bool { isFixedExt(c) || c == ext8 || c == ext16 || c == ext32 }
}

/// The byte in lower-case hex.
private func hex(_ c: UInt8) -> String { String(c, radix: 16) }

/// Writes MessagePack. Integers always take the most compact form, and
/// floats always take 64 bits, as other cty
/// implementations write them.
struct MessagePackWriter {
  private(set) var bytes: [UInt8] = []

  private mutating func write(_ code: UInt8, bigEndian value: UInt64, size: Int) {
    bytes.append(code)
    for shift in stride(from: (size - 1) * 8, through: 0, by: -8) {
      bytes.append(UInt8(truncatingIfNeeded: value >> UInt64(shift)))
    }
  }

  mutating func encodeNil() { bytes.append(MessagePackCode.nil) }

  mutating func encodeBool(_ value: Bool) {
    bytes.append(value ? MessagePackCode.true : MessagePackCode.false)
  }

  mutating func encodeUint(_ n: UInt64) {
    if n <= UInt64(Int8.max) {
      bytes.append(UInt8(n))
    } else if n <= UInt64(UInt8.max) {
      write(MessagePackCode.uint8, bigEndian: n, size: 1)
    } else if n <= UInt64(UInt16.max) {
      write(MessagePackCode.uint16, bigEndian: n, size: 2)
    } else if n <= UInt64(UInt32.max) {
      write(MessagePackCode.uint32, bigEndian: n, size: 4)
    } else {
      write(MessagePackCode.uint64, bigEndian: n, size: 8)
    }
  }

  mutating func encodeInt(_ n: Int64) {
    let bits = UInt64(bitPattern: n)
    if n >= 0 {
      encodeUint(UInt64(n))
    } else if n >= Int64(Int8(bitPattern: MessagePackCode.negFixedNumLow)) {
      bytes.append(UInt8(truncatingIfNeeded: n))
    } else if n >= Int64(Int8.min) {
      write(MessagePackCode.int8, bigEndian: bits, size: 1)
    } else if n >= Int64(Int16.min) {
      write(MessagePackCode.int16, bigEndian: bits, size: 2)
    } else if n >= Int64(Int32.min) {
      write(MessagePackCode.int32, bigEndian: bits, size: 4)
    } else {
      write(MessagePackCode.int64, bigEndian: bits, size: 8)
    }
  }

  mutating func encodeFloat64(_ value: Double) {
    write(MessagePackCode.double, bigEndian: value.bitPattern, size: 8)
  }

  mutating func encodeString(_ value: String) {
    let utf8 = Array(value.utf8)
    let count = UInt64(utf8.count)
    if count < 32 {
      bytes.append(MessagePackCode.fixedStrLow | UInt8(count))
    } else if count < 256 {
      write(MessagePackCode.str8, bigEndian: count, size: 1)
    } else if count <= UInt64(UInt16.max) {
      write(MessagePackCode.str16, bigEndian: count, size: 2)
    } else {
      write(MessagePackCode.str32, bigEndian: count, size: 4)
    }
    bytes += utf8
  }

  mutating func encodeBytes(_ value: [UInt8]) {
    let count = UInt64(value.count)
    if count < 256 {
      write(MessagePackCode.bin8, bigEndian: count, size: 1)
    } else if count <= UInt64(UInt16.max) {
      write(MessagePackCode.bin16, bigEndian: count, size: 2)
    } else {
      write(MessagePackCode.bin32, bigEndian: count, size: 4)
    }
    bytes += value
  }

  mutating func encodeArrayLength(_ length: Int) {
    let count = UInt64(length)
    if count < 16 {
      bytes.append(MessagePackCode.fixedArrayLow | UInt8(count))
    } else if count <= UInt64(UInt16.max) {
      write(MessagePackCode.array16, bigEndian: count, size: 2)
    } else {
      write(MessagePackCode.array32, bigEndian: count, size: 4)
    }
  }

  mutating func encodeMapLength(_ length: Int) {
    let count = UInt64(length)
    if count < 16 {
      bytes.append(MessagePackCode.fixedMapLow | UInt8(count))
    } else if count <= UInt64(UInt16.max) {
      write(MessagePackCode.map16, bigEndian: count, size: 2)
    } else {
      write(MessagePackCode.map32, bigEndian: count, size: 4)
    }
  }

  mutating func encodeExtHeader(type: Int8, length: Int) {
    switch length {
    case 1: bytes.append(MessagePackCode.fixExt1)
    case 2: bytes.append(MessagePackCode.fixExt2)
    case 4: bytes.append(MessagePackCode.fixExt4)
    case 8: bytes.append(MessagePackCode.fixExt8)
    case 16: bytes.append(MessagePackCode.fixExt16)
    default:
      let count = UInt64(length)
      if count <= UInt64(UInt8.max) {
        write(MessagePackCode.ext8, bigEndian: count, size: 1)
      } else if count <= UInt64(UInt16.max) {
        write(MessagePackCode.ext16, bigEndian: count, size: 2)
      } else {
        write(MessagePackCode.ext32, bigEndian: count, size: 4)
      }
    }
    bytes.append(UInt8(bitPattern: type))
  }

  /// Writes bytes that are already MessagePack.
  mutating func writeRaw(_ raw: [UInt8]) { bytes += raw }
}

/// Reads MessagePack from bytes.
struct MessagePackReader {
  private let bytes: [UInt8]
  private var offset = 0

  init(_ bytes: [UInt8]) {
    self.bytes = bytes
  }

  /// Whether every byte is read.
  var isAtEnd: Bool { offset == bytes.count }

  static let endOfInput = CtyError("unexpected end of MessagePack input")

  func peekCode() throws(CtyError) -> UInt8 {
    guard offset < bytes.count else { throw Self.endOfInput }
    return bytes[offset]
  }

  mutating func readCode() throws(CtyError) -> UInt8 {
    let code = try peekCode()
    offset += 1
    return code
  }

  /// Reads `count` bytes.
  mutating func read(_ count: Int) throws(CtyError) -> ArraySlice<UInt8> {
    if count == 0 { return [] }
    let available = bytes.count - offset
    if available < count {
      offset = bytes.count
      throw Self.endOfInput
    }
    defer { offset += count }
    return bytes[offset..<offset + count]
  }

  /// Reads an unsigned big-endian integer of `size` bytes.
  private mutating func readUInt(_ size: Int) throws(CtyError) -> UInt64 {
    try read(size).reduce(0) { $0 << 8 | UInt64($1) }
  }

  /// A length as an `Int`. A length of 32 bits can be too large for an
  /// `Int` of 32 bits. No input that fits in memory has so many bytes or
  /// elements.
  static func length(_ value: UInt64) throws(CtyError) -> Int {
    guard let length = Int(exactly: value) else { throw endOfInput }
    return length
  }

  mutating func decodeBool() throws(CtyError) -> Bool {
    let c = try readCode()
    switch c {
    case MessagePackCode.nil, MessagePackCode.false: return false
    case MessagePackCode.true: return true
    default: throw CtyError("the MessagePack code 0x\(hex(c)) does not start a bool")
    }
  }

  mutating func decodeInt64() throws(CtyError) -> Int64 {
    let c = try readCode()
    return try int64(c)
  }

  private mutating func int64(_ c: UInt8) throws(CtyError) -> Int64 {
    if c == MessagePackCode.nil { return 0 }
    if MessagePackCode.isFixedNum(c) { return Int64(Int8(bitPattern: c)) }
    switch c {
    case MessagePackCode.uint8: return Int64(try readUInt(1))
    case MessagePackCode.int8: return Int64(Int8(truncatingIfNeeded: try readUInt(1)))
    case MessagePackCode.uint16: return Int64(try readUInt(2))
    case MessagePackCode.int16: return Int64(Int16(truncatingIfNeeded: try readUInt(2)))
    case MessagePackCode.uint32: return Int64(try readUInt(4))
    case MessagePackCode.int32: return Int64(Int32(truncatingIfNeeded: try readUInt(4)))
    case MessagePackCode.uint64, MessagePackCode.int64: return Int64(bitPattern: try readUInt(8))
    default: throw CtyError("the MessagePack code 0x\(hex(c)) does not start an integer")
    }
  }

  mutating func decodeUint64() throws(CtyError) -> UInt64 {
    let c = try readCode()
    if c == MessagePackCode.nil { return 0 }
    if MessagePackCode.isFixedNum(c) { return UInt64(bitPattern: Int64(Int8(bitPattern: c))) }
    switch c {
    case MessagePackCode.uint8, MessagePackCode.uint16, MessagePackCode.uint32,
      MessagePackCode.uint64:
      let size =
        [MessagePackCode.uint8: 1, MessagePackCode.uint16: 2, MessagePackCode.uint32: 4][c] ?? 8
      return try readUInt(size)
    case MessagePackCode.int8:
      return UInt64(bitPattern: Int64(Int8(truncatingIfNeeded: try readUInt(1))))
    case MessagePackCode.int16:
      return UInt64(bitPattern: Int64(Int16(truncatingIfNeeded: try readUInt(2))))
    case MessagePackCode.int32:
      return UInt64(bitPattern: Int64(Int32(truncatingIfNeeded: try readUInt(4))))
    case MessagePackCode.int64:
      return try readUInt(8)
    default: throw CtyError("the MessagePack code 0x\(hex(c)) does not start an integer")
    }
  }

  mutating func decodeFloat64() throws(CtyError) -> Double {
    let c = try readCode()
    switch c {
    case MessagePackCode.float:
      return Double(Float(bitPattern: UInt32(try readUInt(4))))
    case MessagePackCode.double:
      return Double(bitPattern: try readUInt(8))
    default:
      do {
        return Double(try int64(c))
      } catch {
        throw CtyError("the MessagePack code 0x\(hex(c)) does not start a number")
      }
    }
  }

  /// The length of a string or binary, or `nil` for nil.
  private mutating func bytesLength(_ c: UInt8) throws(CtyError) -> Int? {
    if c == MessagePackCode.nil { return nil }
    if MessagePackCode.isFixedString(c) { return Int(c & 0x1f) }
    switch c {
    case MessagePackCode.str8, MessagePackCode.bin8: return Int(try readUInt(1))
    case MessagePackCode.str16, MessagePackCode.bin16: return Int(try readUInt(2))
    case MessagePackCode.str32, MessagePackCode.bin32: return try Self.length(try readUInt(4))
    default: throw CtyError("the MessagePack code 0x\(hex(c)) does not start a string or binary")
    }
  }

  /// The bytes of a string or binary, or `nil` for nil.
  mutating func decodeBytes() throws(CtyError) -> ArraySlice<UInt8>? {
    guard let length = try bytesLength(try readCode()) else { return nil }
    return try read(length)
  }

  /// The UTF-8 of a string or binary, with nil as no bytes.
  mutating func decodeStringBytes() throws(CtyError) -> ArraySlice<UInt8> {
    try decodeBytes() ?? []
  }

  /// A string or binary as a string. Bytes that are not valid UTF-8 become
  /// U+FFFD, because a Swift string cannot hold them.
  mutating func decodeString() throws(CtyError) -> String {
    String(decoding: try decodeStringBytes(), as: UTF8.self)
  }

  /// The length of an array, or `nil` for nil.
  mutating func decodeArrayLength() throws(CtyError) -> Int? {
    try arrayLength(try readCode())
  }

  private mutating func arrayLength(_ c: UInt8) throws(CtyError) -> Int? {
    if c == MessagePackCode.nil { return nil }
    if MessagePackCode.isFixedArray(c) { return Int(c & 0x0f) }
    switch c {
    case MessagePackCode.array16: return Int(try readUInt(2))
    case MessagePackCode.array32: return try Self.length(try readUInt(4))
    default: throw CtyError("the MessagePack code 0x\(hex(c)) does not start an array")
    }
  }

  /// The length of a map, or `nil` for nil. An extension header
  /// before the map is skipped.
  mutating func decodeMapLength() throws(CtyError) -> Int? {
    var c = try readCode()
    if MessagePackCode.isExt(c) {
      // Skip the type, then as many bytes as the length has.
      _ = try readCode()
      let lengthSize =
        [MessagePackCode.ext8: 1, MessagePackCode.ext16: 2, MessagePackCode.ext32: 4][c] ?? 0
      for _ in 0..<lengthSize { _ = try readCode() }
      c = try readCode()
    }
    return try mapLength(c)
  }

  private mutating func mapLength(_ c: UInt8) throws(CtyError) -> Int? {
    if c == MessagePackCode.nil { return nil }
    if MessagePackCode.isFixedMap(c) { return Int(c & 0x0f) }
    switch c {
    case MessagePackCode.map16: return Int(try readUInt(2))
    case MessagePackCode.map32: return try Self.length(try readUInt(4))
    default: throw CtyError("the MessagePack code 0x\(hex(c)) does not start a map")
    }
  }

  /// The length of the body of an extension.
  private mutating func extLength(_ c: UInt8) throws(CtyError) -> Int {
    switch c {
    case MessagePackCode.fixExt1: return 1
    case MessagePackCode.fixExt2: return 2
    case MessagePackCode.fixExt4: return 4
    case MessagePackCode.fixExt8: return 8
    case MessagePackCode.fixExt16: return 16
    case MessagePackCode.ext8: return Int(try readUInt(1))
    case MessagePackCode.ext16: return Int(try readUInt(2))
    case MessagePackCode.ext32: return try Self.length(try readUInt(4))
    default: throw CtyError("the MessagePack code 0x\(hex(c)) does not start an extension")
    }
  }

  /// The type and the body length of an extension.
  mutating func decodeExtHeader() throws(CtyError) -> (type: Int8, length: Int) {
    let length = try extLength(try readCode())
    let type = Int8(bitPattern: try readCode())
    return (type, length)
  }

  /// Skips the next value, with its elements. It keeps a count of the
  /// values left to skip, not a stack of calls.
  mutating func skip() throws(CtyError) {
    // The count can be too large for an `Int` of 32 bits.
    var remaining: UInt64 = 1
    while remaining > 0 {
      remaining -= 1
      let c = try readCode()
      if MessagePackCode.isFixedNum(c) { continue }
      if MessagePackCode.isFixedMap(c) || c == MessagePackCode.map16 || c == MessagePackCode.map32 {
        remaining += 2 * UInt64(try mapLength(c) ?? 0)
        continue
      }
      if MessagePackCode.isFixedArray(c) || c == MessagePackCode.array16
        || c == MessagePackCode.array32
      {
        remaining += UInt64(try arrayLength(c) ?? 0)
        continue
      }
      if MessagePackCode.isFixedString(c) {
        _ = try read(try bytesLength(c) ?? 0)
        continue
      }
      switch c {
      case MessagePackCode.nil, MessagePackCode.false, MessagePackCode.true: break
      case MessagePackCode.uint8, MessagePackCode.int8: _ = try read(1)
      case MessagePackCode.uint16, MessagePackCode.int16: _ = try read(2)
      case MessagePackCode.uint32, MessagePackCode.int32, MessagePackCode.float: _ = try read(4)
      case MessagePackCode.uint64, MessagePackCode.int64, MessagePackCode.double: _ = try read(8)
      case MessagePackCode.bin8, MessagePackCode.bin16, MessagePackCode.bin32,
        MessagePackCode.str8, MessagePackCode.str16, MessagePackCode.str32:
        _ = try read(try bytesLength(c) ?? 0)
      case _ where MessagePackCode.isExt(c):
        _ = try read(try extLength(c) + 1)
      default:
        throw CtyError("unknown MessagePack code 0x\(hex(c))")
      }
    }
  }
}
