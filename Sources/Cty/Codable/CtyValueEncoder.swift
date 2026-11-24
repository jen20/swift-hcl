// The target type leads the conversion. The encoder first lets each
// `Encodable` value write what it has into a small record, and then converts
// the record to the target type. The record of a container keeps its
// elements as `Encodable` values, so the encoder converts each element only
// when the conversion reaches it, with the type that the target type gives it.

import Foundation

/// Converts `Encodable` Swift values to cty values of a given type.
///
/// The target type leads the conversion:
///
/// - `nil` gives a null value of any type. The encoder unwraps an optional.
/// - A `Bool` gives a bool. A Swift integer, float or `Decimal` gives a
///   number. A `String` gives a string.
/// - A value that encodes as an array (an unkeyed container), such as an
///   `Array` or a `Set`, gives a list, a set or a tuple.
/// - A `Dictionary` with `String` keys gives a map or an object. A missing
///   attribute of an object is null.
/// - A value that encodes with a keyed container, such as a struct, gives
///   an object: its coding keys are the attribute names.
///   An attribute that the value does not encode is null,
///   and a key that the object type does not have is left out. A struct
///   also gives a tuple: its keys in the order that it encodes them give
///   the elements.
/// - A ``CtyValue`` passes through, converted to the target type. It is the
///   only Swift value that gives a value of the dynamic type.
/// - A value of the native type of a capsule type gives a capsule value.
///
/// The errors are for the developer of the calling program: an
/// error means that the Swift value does not fit the type. Each one is a
/// ``CtyPathError`` with the path in the result, unless an `encode(to:)`
/// method threw its own error.
///
/// Because nested `encode(to:)` calls recurse on the Swift call stack, the
/// encoder's stack depth is bounded by the nesting depth of the Swift value.
public struct CtyValueEncoder: Sendable {
  /// Information for the `encode(to:)` methods, as `Encoder.userInfo`.
  public let userInfo: [CodingUserInfoKey: any Sendable]

  /// An encoder with the information for the `encode(to:)` methods.
  public init(userInfo: [CodingUserInfoKey: any Sendable] = [:]) {
    self.userInfo = userInfo
  }

  /// The cty value of the Swift value, which conforms to the type.
  ///
  /// The type serves as a hint for the Swift values that can give more than
  /// one kind of value. An array, for example, can give a list, a set or a
  /// tuple.
  ///
  /// - Throws: A ``CtyPathError`` if the Swift value does not fit the type,
  ///   including a NaN for a number, or the error of an `encode(to:)` method.
  public func encode<T: Encodable>(_ value: T, as type: CtyType) throws -> CtyValue {
    let context = CtyCodableEncodingContext(userInfo: userInfo)
    return try context.value(of: value, as: type, path: CtyPath(), codingPath: [])
  }
}

/// The state that every level of one encoding shares.
struct CtyCodableEncodingContext {
  let userInfo: [CodingUserInfoKey: any Sendable]

  /// The record that a Swift value writes into an encoder.
  enum Record {
    /// The value asked for no container, as an empty struct does.
    case none
    case null
    case bool(Bool)
    case int(Int64, type: Any.Type)
    case uint(UInt64, type: Any.Type)
    case double(Double, type: Any.Type)
    case string(String)
    case decimal(Decimal)
    /// A value that a container got, with its coding path. The encoder
    /// converts it later.
    case encodable(any Encodable, codingPath: [any CodingKey])
    /// The record of another encoder: a nested container or a super
    /// encoder.
    case encoder(CtyCodableEncoder)
    case keyed(CtyCodableKeyedRecord)
    case unkeyed(CtyCodableUnkeyedRecord)

    /// The record of a value that a container got: the content of a
    /// primitive, or else the value itself.
    init(_ value: any Encodable, codingPath: @autoclosure () -> [any CodingKey]) {
      self =
        (value as? any CtyCodablePrimitive)?.encodedRecord
        ?? .encodable(value, codingPath: codingPath())
    }
  }

  /// The cty value of an `Encodable` value.
  func value(of value: any Encodable, as type: CtyType, path: CtyPath, codingPath: [any CodingKey])
    throws -> CtyValue
  {
    var value = value
    while let optional = value as? any CtyCodableEncodableOptional {
      guard let wrapped = optional.ctyCodableWrapped else { return .null(type) }
      value = wrapped
    }

    if let value = value as? CtyValue {
      do {
        return try value.converted(to: type)
      } catch {
        throw CtyPathError(path: path, message: "unsuitable value: \(error)")
      }
    }

    if type.isCapsuleType {
      let node = type.capsuleNode("not a capsule type")
      if let native = node.asNative(value) {
        return .capsule(type, native)
      }
      throw CtyPathError(
        path: path,
        message:
          "value of type \(ctyCodableTypeName(Swift.type(of: value))) not compatible with \(type)"
      )
    }

    let typeName = ctyCodableTypeName(Swift.type(of: value))

    if let decimal = value as? Decimal {
      return try self.value(of: .decimal(decimal), typeName: typeName, as: type, path: path)
    }

    var dictionary: CtyCodableKeyedRecord.Dictionary? = nil
    if let dictionaryType = Swift.type(of: value) as? any CtyCodableDictionary.Type {
      dictionary = .init(
        keyTypeName: ctyCodableTypeName(dictionaryType.ctyCodableKeyType),
        hasStringKeys: dictionaryType.ctyCodableHasStringKeys)
      if !dictionaryType.ctyCodableHasStringKeys {
        // The error for the key type comes before those of the elements.
        let record = CtyCodableKeyedRecord(typeName: typeName, dictionary: dictionary)
        return try self.value(of: .keyed(record), typeName: typeName, as: type, path: path)
      }
    }

    let encoder = CtyCodableEncoder(
      context: self, codingPath: codingPath, typeName: typeName, dictionary: dictionary)
    try value.encode(to: encoder)
    return try self.value(of: encoder.record, typeName: typeName, as: type, path: path)
  }

  /// The message for a Swift value that cannot give a value of the type.
  private func mismatch(_ typeName: String, _ type: CtyType) -> String {
    let name =
      switch type {
      case .bool: "bool"
      case .number: "number"
      case .string: "string"
      default: type.description
      }
    return "can't convert Swift \(typeName) to \(name)"
  }

  /// The cty value of a record.
  func value(of record: Record, typeName: String, as type: CtyType, path: CtyPath) throws
    -> CtyValue
  {
    switch record {
    case .null:
      return .null(type)
    case .encodable(let value, let codingPath):
      return try self.value(of: value, as: type, path: path, codingPath: codingPath)
    case .encoder(let encoder):
      return try self.value(of: encoder.record, typeName: encoder.typeName, as: type, path: path)
    default:
      break
    }

    let recordTypeName =
      switch record {
      case .bool: "Bool"
      case .string: "String"
      case .decimal: "Decimal"
      case .int(_, let type), .uint(_, let type), .double(_, let type): "\(type)"
      case .keyed(let keyed): keyed.typeName
      case .unkeyed(let unkeyed): unkeyed.typeName
      default: typeName
      }

    switch type {
    case .bool:
      if case .bool(let bool) = record { return .bool(bool) }
    case .number:
      switch record {
      case .int(let int, _): return .number(int)
      case .uint(let uint, _): return .number(uint)
      case .double(let double, _):
        guard !double.isNaN else { throw CtyPathError(path: path, message: "cty has no NaN") }
        return .number(double)
      case .decimal(let decimal):
        guard !decimal.isNaN else { throw CtyPathError(path: path, message: "cty has no NaN") }
        return .number(decimal)
      default: break
      }
    case .string:
      if case .string(let string) = record { return .string(string) }
    case .dynamic:
      throw CtyPathError(
        path: path,
        message: "can't convert Swift \(recordTypeName) dynamically; only CtyValue allowed")
    default:
      switch type.kind {
      case .list(let elementType):
        if case .unkeyed(let unkeyed) = record {
          return try list(unkeyed, elementType: elementType, path: path)
        }
      case .map(let elementType):
        if case .keyed(let keyed) = record, let dictionary = keyed.dictionary {
          try checkStringKeys(dictionary, path: path)
          return try map(keyed, elementType: elementType, path: path)
        }
      case .set(let elementType):
        if case .unkeyed(let unkeyed) = record {
          return try set(unkeyed, elementType: elementType, path: path)
        }
      case .object(let type):
        switch record {
        case .none:
          return try object(CtyCodableKeyedRecord(typeName: typeName), type: type, path: path)
        case .keyed(let keyed):
          if let dictionary = keyed.dictionary { try checkStringKeys(dictionary, path: path) }
          return try object(keyed, type: type, path: path)
        default: break
        }
      case .tuple(let types):
        switch record {
        case .none:
          return try tuple(
            fields: CtyCodableKeyedRecord(typeName: typeName), types: types, path: path)
        case .keyed(let keyed) where keyed.dictionary == nil:
          return try tuple(fields: keyed, types: types, path: path)
        case .unkeyed(let unkeyed):
          return try tuple(unkeyed, types: types, path: path)
        default: break
        }
      case .capsule:
        throw CtyPathError(
          path: path,
          message:
            "value of type \(recordTypeName) not compatible with \(type)")
      case .bool, .number, .string, .dynamic:
        break
      }
    }
    throw CtyPathError(path: path, message: mismatch(recordTypeName, type))
  }

  private func checkStringKeys(_ dictionary: CtyCodableKeyedRecord.Dictionary, path: CtyPath)
    throws
  {
    guard dictionary.hasStringKeys else {
      throw CtyPathError(
        path: path,
        message:
          "can't convert Swift dictionary with key type \(dictionary.keyTypeName); key type must be string"
      )
    }
  }

  private func list(_ record: CtyCodableUnkeyedRecord, elementType: CtyType, path: CtyPath)
    throws -> CtyValue
  {
    var path = path
    var values: [CtyValue] = []
    values.reserveCapacity(record.elements.count)
    for (index, element) in record.elements.enumerated() {
      path.append(.index(.number(index)))
      values.append(try value(of: element, typeName: record.typeName, as: elementType, path: path))
      path.removeLast()
    }
    return try CtyPathError.at(path) {
      try .list(of: CtyValue.elementType(of: values, otherwise: elementType), values)
    }
  }

  private func map(_ record: CtyCodableKeyedRecord, elementType: CtyType, path: CtyPath)
    throws -> CtyValue
  {
    var path = path
    var values: [String: CtyValue] = [:]
    for (key, element) in record.entries {
      path.append(.index(.string(key)))
      values[key] = try value(of: element, typeName: record.typeName, as: elementType, path: path)
      path.removeLast()
    }
    let ordered = CtyValue.valuesInKeyOrder(values)
    return try CtyPathError.at(path) {
      try .map(of: CtyValue.elementType(of: ordered, otherwise: elementType), values)
    }
  }

  private func set(_ record: CtyCodableUnkeyedRecord, elementType: CtyType, path: CtyPath)
    throws -> CtyValue
  {
    let values = try record.elements.map {
      try value(of: $0, typeName: record.typeName, as: elementType, path: path)
    }
    return try CtyPathError.at(path) {
      try .set(of: CtyValue.elementType(of: values, otherwise: elementType), values)
    }
  }

  /// This walks the attributes in name order, so the first error is always
  /// the same one.
  private func object(
    _ record: CtyCodableKeyedRecord, type: CtyType.ObjectType, path: CtyPath
  ) throws -> CtyValue {
    let attributes = type.sortedAttributes
    if attributes.isEmpty { return .emptyObject }
    var entries: [String: Record] = [:]
    for (key, element) in record.entries { entries[key] = element }
    var path = path
    var values: [String: CtyValue] = [:]
    for (name, attributeType) in attributes {
      guard let element = entries[name] else {
        values[name] = .null(attributeType)
        continue
      }
      path.append(.attribute(name))
      values[name] = try value(
        of: element, typeName: record.typeName, as: attributeType, path: path)
      path.removeLast()
    }
    return .object(values)
  }

  private func tuple(
    _ record: CtyCodableUnkeyedRecord, types elementTypes: [CtyType], path: CtyPath
  ) throws -> CtyValue {
    guard record.elements.count == elementTypes.count else {
      throw CtyPathError(
        path: path,
        message: "wrong number of elements \(record.elements.count); need \(elementTypes.count)")
    }
    return try tuple(record.elements, typeName: record.typeName, types: elementTypes, path: path)
  }

  private func tuple(
    fields record: CtyCodableKeyedRecord, types elementTypes: [CtyType], path: CtyPath
  ) throws -> CtyValue {
    guard record.entries.count == elementTypes.count else {
      throw CtyPathError(
        path: path,
        message:
          "the value has \(record.entries.count) fields, but the tuple type has \(elementTypes.count) elements"
      )
    }
    return try tuple(
      record.entries.map(\.record), typeName: record.typeName, types: elementTypes, path: path)
  }

  private func tuple(_ elements: [Record], typeName: String, types: [CtyType], path: CtyPath)
    throws -> CtyValue
  {
    if types.isEmpty { return .emptyTuple }
    var path = path
    var values: [CtyValue] = []
    for (index, (element, type)) in zip(elements, types).enumerated() {
      path.append(.index(.number(index)))
      values.append(try value(of: element, typeName: typeName, as: type, path: path))
      path.removeLast()
    }
    return .tuple(values)
  }
}

/// The record of a keyed container.
///
/// It is a class because a container and the encoder of a nested value write
/// into one record.
final class CtyCodableKeyedRecord {
  /// The key type of a dictionary.
  struct Dictionary {
    let keyTypeName: String
    let hasStringKeys: Bool
  }

  let typeName: String
  /// The key type, if the value is a dictionary.
  let dictionary: Dictionary?
  /// The entries in the order that the value encoded them.
  var entries: [(key: String, record: CtyCodableEncodingContext.Record)] = []
  /// The index of each key in `entries`.
  private var indexes: [String: Int] = [:]

  init(typeName: String, dictionary: Dictionary? = nil) {
    self.typeName = typeName
    self.dictionary = dictionary
  }

  /// Sets the record of a key. A key that is already there keeps its
  /// place.
  func set(_ key: String, _ record: CtyCodableEncodingContext.Record) {
    if let index = indexes[key] {
      entries[index].record = record
    } else {
      indexes[key] = entries.count
      entries.append((key, record))
    }
  }
}

/// The record of an unkeyed container.
///
/// It is a class because a container and the encoder of a nested value write
/// into one record.
final class CtyCodableUnkeyedRecord {
  let typeName: String
  var elements: [CtyCodableEncodingContext.Record] = []

  init(typeName: String) {
    self.typeName = typeName
  }
}

/// The `Encoder` that a Swift value writes into.
///
/// It is a class because the `Encoder` methods are not mutating, and it
/// records the container that the Swift value asks for.
final class CtyCodableEncoder: Encoder {
  let context: CtyCodableEncodingContext
  let codingPath: [any CodingKey]
  let typeName: String
  let dictionary: CtyCodableKeyedRecord.Dictionary?
  var record: CtyCodableEncodingContext.Record = .none

  var userInfo: [CodingUserInfoKey: Any] { context.userInfo }

  init(
    context: CtyCodableEncodingContext, codingPath: [any CodingKey], typeName: String,
    dictionary: CtyCodableKeyedRecord.Dictionary? = nil
  ) {
    self.context = context
    self.codingPath = codingPath
    self.typeName = typeName
    self.dictionary = dictionary
  }

  /// The keyed record, which the first request makes.
  private var keyedRecord: CtyCodableKeyedRecord {
    if case .keyed(let keyed) = record { return keyed }
    precondition(
      { if case .none = record { true } else { false } }(),
      "an encoder can give only one kind of container")
    let keyed = CtyCodableKeyedRecord(typeName: typeName, dictionary: dictionary)
    record = .keyed(keyed)
    return keyed
  }

  /// The unkeyed record, which the first request makes.
  private var unkeyedRecord: CtyCodableUnkeyedRecord {
    if case .unkeyed(let unkeyed) = record { return unkeyed }
    precondition(
      { if case .none = record { true } else { false } }(),
      "an encoder can give only one kind of container")
    let unkeyed = CtyCodableUnkeyedRecord(typeName: typeName)
    record = .unkeyed(unkeyed)
    return unkeyed
  }

  func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
    KeyedEncodingContainer(
      CtyCodableKeyedEncodingContainer<Key>(encoder: self, record: keyedRecord))
  }

  func unkeyedContainer() -> any UnkeyedEncodingContainer {
    CtyCodableUnkeyedEncodingContainer(encoder: self, record: unkeyedRecord)
  }

  func singleValueContainer() -> any SingleValueEncodingContainer {
    CtyCodableSingleValueEncodingContainer(encoder: self)
  }

  /// An encoder for a nested container or a super encoder.
  func child(_ key: any CodingKey) -> CtyCodableEncoder {
    CtyCodableEncoder(context: context, codingPath: codingPath + [key], typeName: typeName)
  }
}

/// A coding key for an index or a name that the encoder makes itself.
struct CtyCodableCodingKey: CodingKey {
  let stringValue: String
  let intValue: Int?

  init(stringValue: String) {
    self.stringValue = stringValue
    self.intValue = nil
  }

  init(intValue: Int) {
    self.stringValue = "Index \(intValue)"
    self.intValue = intValue
  }

  static let `super` = CtyCodableCodingKey(stringValue: "super")
}

private struct CtyCodableKeyedEncodingContainer<Key: CodingKey>: KeyedEncodingContainerProtocol {
  let encoder: CtyCodableEncoder
  let record: CtyCodableKeyedRecord

  var codingPath: [any CodingKey] { encoder.codingPath }

  mutating func encodeNil(forKey key: Key) { record.set(key.stringValue, .null) }
  mutating func encode<T: Encodable>(_ value: T, forKey key: Key) {
    record.set(key.stringValue, .init(value, codingPath: codingPath + [key]))
  }

  mutating func nestedContainer<NestedKey: CodingKey>(
    keyedBy keyType: NestedKey.Type, forKey key: Key
  ) -> KeyedEncodingContainer<NestedKey> {
    let child = encoder.child(key)
    record.set(key.stringValue, .encoder(child))
    return child.container(keyedBy: keyType)
  }

  mutating func nestedUnkeyedContainer(forKey key: Key) -> any UnkeyedEncodingContainer {
    let child = encoder.child(key)
    record.set(key.stringValue, .encoder(child))
    return child.unkeyedContainer()
  }

  mutating func superEncoder() -> any Encoder {
    let child = encoder.child(CtyCodableCodingKey.super)
    record.set(CtyCodableCodingKey.super.stringValue, .encoder(child))
    return child
  }

  mutating func superEncoder(forKey key: Key) -> any Encoder {
    let child = encoder.child(key)
    record.set(key.stringValue, .encoder(child))
    return child
  }
}

private struct CtyCodableUnkeyedEncodingContainer: UnkeyedEncodingContainer {
  let encoder: CtyCodableEncoder
  let record: CtyCodableUnkeyedRecord

  var codingPath: [any CodingKey] { encoder.codingPath }
  var count: Int { record.elements.count }

  mutating func encodeNil() { record.elements.append(.null) }
  mutating func encode<T: Encodable>(_ value: T) {
    record.elements.append(
      .init(value, codingPath: codingPath + [CtyCodableCodingKey(intValue: count)]))
  }

  mutating func nestedContainer<NestedKey: CodingKey>(keyedBy keyType: NestedKey.Type)
    -> KeyedEncodingContainer<NestedKey>
  {
    let child = encoder.child(CtyCodableCodingKey(intValue: count))
    record.elements.append(.encoder(child))
    return child.container(keyedBy: keyType)
  }

  mutating func nestedUnkeyedContainer() -> any UnkeyedEncodingContainer {
    let child = encoder.child(CtyCodableCodingKey(intValue: count))
    record.elements.append(.encoder(child))
    return child.unkeyedContainer()
  }

  mutating func superEncoder() -> any Encoder {
    let child = encoder.child(CtyCodableCodingKey(intValue: count))
    record.elements.append(.encoder(child))
    return child
  }
}

private struct CtyCodableSingleValueEncodingContainer: SingleValueEncodingContainer {
  let encoder: CtyCodableEncoder

  var codingPath: [any CodingKey] { encoder.codingPath }

  mutating func encodeNil() { encoder.record = .null }
  mutating func encode<T: Encodable>(_ value: T) {
    encoder.record = .init(value, codingPath: codingPath)
  }
}
