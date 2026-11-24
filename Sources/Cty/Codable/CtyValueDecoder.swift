// The decoder gives the value to the `init(from:)` of the target type. Each
// container checks the cty type of the value against what the Swift type
// asks for.

import Foundation

/// Converts cty values to `Decodable` Swift values.
///
/// The Swift type asks for what it needs, and the decoder gives it the
/// value:
///
/// - A ``CtyValue`` gets the value as it is, even if it is unknown. It is
///   the only Swift type that can get an unknown value.
/// - An optional gets `nil` for a null value. Any other Swift type fails
///   on a null value, with "null value is not allowed". (For a null list
///   or map, use an optional array or dictionary.)
/// - `Bool` requires a bool, `String` requires a string, and Swift integers,
///   floating-point types, and `Decimal` require a number. An integer must be
///   whole and within its target range. A float may lose precision, but
///   cannot overflow to infinity.
/// - A type that decodes from an unkeyed container, such as an `Array` or a
///   `Set`, needs a list, a set or a tuple.
/// - A `Dictionary` needs a map.
/// - A type that decodes from a keyed container, such as a struct, needs an
///   object: its coding keys are the attribute names.
///   A key that the object does not have is a missing
///   required attribute, unless the type uses `decodeIfPresent`, and an
///   attribute that the type does not decode is unsupported. The type can
///   also get a tuple, if its coding keys have integer values, which are
///   the indexes of the elements.
/// - The native type of a capsule type gets the encapsulated value.
///
/// The errors are for the users of the calling program: an error
/// means that the value does not fit the Swift type. Each one is a
/// ``CtyPathError`` with the path in the value, unless an `init(from:)`
/// threw its own error.
///
/// The `init(from:)` initializers call each other, so the decoder uses the
/// system stack to the depth of the Swift type. A Swift type that contains
/// itself can take a value as deep as the value is. So that such a value
/// cannot crash the program, the decoder fails on a value that
/// is nested more than ``maximumDepth`` levels deep.
public struct CtyValueDecoder: Sendable {
  /// Information for the `init(from:)` initializers, as `Decoder.userInfo`.
  public let userInfo: [CodingUserInfoKey: any Sendable]

  /// The greatest depth of a value that the decoder decodes. The default
  /// is 128, which a debug build decodes on a thread with a stack of
  /// 512 KiB. Each level of the Swift type takes some of the system stack,
  /// so a greater depth can crash the program on a thread with a small
  /// stack.
  public let maximumDepth: Int

  /// A decoder with the information for the `init(from:)` initializers and
  /// the greatest depth of a value to decode.
  public init(userInfo: [CodingUserInfoKey: any Sendable] = [:], maximumDepth: Int = 128) {
    self.userInfo = userInfo
    self.maximumDepth = maximumDepth
  }

  /// The Swift value of the cty value.
  ///
  /// A known value with marks, at any depth that the type reads, throws
  /// a ``CtyPathError``. Unmark the value first. A
  /// ``CtyValue`` in the type takes a marked value as it is.
  ///
  /// - Throws: A ``CtyPathError`` if the value does not fit the type or
  ///   has marks, or the error of an `init(from:)`.
  public func decode<T: Decodable>(_ type: T.Type, from value: CtyValue) throws -> T {
    let context = CtyCodableDecodingContext(userInfo: userInfo, maximumDepth: maximumDepth)
    return try context.unbox(type, from: value, path: CtyPath(), codingPath: [], depth: 0)
  }
}

/// The state that every level of one decoding shares.
struct CtyCodableDecodingContext {
  let userInfo: [CodingUserInfoKey: any Sendable]
  let maximumDepth: Int

  /// The Swift value of a cty value.
  func unbox<T: Decodable>(
    _ type: T.Type, from value: CtyValue, path: CtyPath, codingPath: [any CodingKey], depth: Int
  ) throws -> T {
    // A CtyValue or an optional CtyValue gets the value as it is, even a
    // null value.
    if T.self == CtyValue.self { return value as! T }
    if T.self == CtyValue?.self { return CtyValue?.some(value) as! T }

    guard depth <= maximumDepth else {
      throw CtyPathError(
        path: path, message: "value is nested more than \(maximumDepth) levels deep")
    }

    let decoder = CtyCodableValueDecoder(
      context: self, value: value, path: path, codingPath: codingPath, depth: depth,
      isDictionary: T.self is any CtyCodableDictionary.Type)

    // An optional decodes nil itself, through decodeNil.
    if T.self is any CtyCodableOptional.Type {
      return try T(from: decoder)
    }

    try decoder.checkKnownAndNotNull()
    if value.isMarked {
      throw CtyPathError(path: path, message: "value is marked, so must be unmarked first")
    }

    if value.type.isCapsuleType {
      guard let native = value.encapsulatedValue as? T else {
        throw decoder.incorrectType()
      }
      return native
    }

    if T.self == Decimal.self {
      guard value.type == .number else {
        throw CtyPathError(path: path, message: "number value is required")
      }
      guard let decimal = value.decimalValue else {
        throw CtyPathError(path: path, message: "value must be a number that a Decimal can hold")
      }
      return decimal as! T
    }

    let result = try T(from: decoder)
    try decoder.checkAllUsed()
    return result
  }
}

/// The `Decoder` for one value.
///
/// It is a class because the `Decoder` methods are not mutating, and it records
/// which containers the Swift type asked for.
final class CtyCodableValueDecoder: Decoder {
  /// The containers that the Swift type asked for.
  private enum Use {
    case none
    case keyed
    case other
  }

  let context: CtyCodableDecodingContext
  let value: CtyValue
  let path: CtyPath
  let codingPath: [any CodingKey]
  let depth: Int
  /// Whether the Swift type is a dictionary, which needs a map.
  let isDictionary: Bool
  private var use = Use.none
  /// The names of the attributes that the Swift type looked at.
  private var usedNames: Set<String> = []

  var userInfo: [CodingUserInfoKey: Any] { context.userInfo }

  init(
    context: CtyCodableDecodingContext, value: CtyValue, path: CtyPath,
    codingPath: [any CodingKey], depth: Int, isDictionary: Bool = false
  ) {
    self.context = context
    self.value = value
    self.path = path
    self.codingPath = codingPath
    self.depth = depth
    self.isDictionary = isDictionary
  }

  func error(_ message: String) -> CtyPathError {
    CtyPathError(path: path, message: message)
  }

  func incorrectType() -> CtyPathError {
    error("incorrect type \(value.type.friendlyName)")
  }

  func checkKnownAndNotNull() throws {
    if value.isNull { throw error("null value is not allowed") }
    if !value.isKnown { throw error("value must be known") }
  }

  /// Checks that the value can give a container or a primitive, and that
  /// the value is not a capsule.
  private func checkContainerValue() throws {
    try checkKnownAndNotNull()
    if value.type.isCapsuleType { throw incorrectType() }
  }

  /// Records that the Swift type looked at an attribute.
  func markUsed(_ name: String) {
    if use == .keyed && !isDictionary { usedNames.insert(name) }
  }

  /// Fails if the value has more than the Swift type took.
  func checkAllUsed() throws {
    guard !isDictionary else { return }
    switch use {
    case .other:
      return
    case .keyed:
      guard value.type.isObjectType else { return }
    case .none:
      // A struct with no fields asks for no container.
      if value.type.isTupleType {
        if value.type.length != 0 { throw error("a tuple of 0 elements is required") }
        return
      }
      guard value.type.isObjectType else { throw error("object or tuple value is required") }
    }
    for name in value.type.attributeTypes.keys.sorted() where !usedNames.contains(name) {
      var path = path
      path.append(.attribute(name))
      throw CtyPathError(path: path, message: "unsupported attribute \(quoteString(name))")
    }
  }

  /// A decoder for an element of the value.
  func child(_ value: CtyValue, step: CtyPathStep?, key: any CodingKey) -> CtyCodableValueDecoder {
    var path = path
    if let step { path.append(step) }
    return CtyCodableValueDecoder(
      context: context, value: value, path: path, codingPath: codingPath + [key], depth: depth + 1
    )
  }

  /// The Swift value of an element of the value.
  func unbox<T: Decodable>(
    _ type: T.Type, _ value: CtyValue, step: CtyPathStep?, key: any CodingKey
  )
    throws -> T
  {
    var path = path
    if let step { path.append(step) }
    return try context.unbox(
      type, from: value, path: path, codingPath: codingPath + [key], depth: depth + 1)
  }

  func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
    try checkContainerValue()
    let valueType = value.type
    let kind: CtyCodableKeyedDecodingContainer<Key>.Kind
    if isDictionary {
      guard valueType.isMapType else { throw error("map or object value is required") }
      kind = .map(value.dictionaryValue)
    } else if valueType.isObjectType {
      kind = .object(value.dictionaryValue)
    } else if valueType.isTupleType {
      if let caseCount = ctyCodableCaseCount(Key.self), caseCount != valueType.length {
        throw error("a tuple of \(caseCount) elements is required")
      }
      kind = .tuple(value.arrayValue)
    } else {
      throw error("object or tuple value is required")
    }
    if use == .none { use = .keyed }
    return KeyedDecodingContainer(CtyCodableKeyedDecodingContainer<Key>(decoder: self, kind: kind))
  }

  func unkeyedContainer() throws -> any UnkeyedDecodingContainer {
    try checkContainerValue()
    let valueType = value.type
    guard valueType.isListType || valueType.isSetType || valueType.isTupleType else {
      throw error("list or set value is required")
    }
    use = .other
    return CtyCodableUnkeyedDecodingContainer(
      decoder: self, elements: value.elements.map(\.value), isSet: valueType.isSetType)
  }

  func singleValueContainer() throws -> any SingleValueDecodingContainer {
    use = .other
    return CtyCodableSingleValueDecodingContainer(decoder: self)
  }

  func decodeBool() throws -> Bool {
    try checkContainerValue()
    guard value.type == .bool else { throw error("bool value is required") }
    return value.boolValue
  }

  func decodeString() throws -> String {
    try checkContainerValue()
    guard value.type == .string else { throw error("string value is required") }
    return value.stringValue
  }

  /// The number of the value.
  private func number() throws -> BigNumber.Float {
    try checkContainerValue()
    guard value.type == .number else { throw error("number value is required") }
    return value.numberStorage
  }

  func decodeInteger<T: FixedWidthInteger & SignedInteger>(_ type: T.Type) throws -> T {
    let (int, accuracy) = try number().int64
    guard accuracy == .exact, let result = T(exactly: int) else {
      throw error("value must be a whole number, between \(T.min) and \(T.max)")
    }
    return result
  }

  func decodeInteger<T: FixedWidthInteger & UnsignedInteger>(_ type: T.Type) throws -> T {
    let number = try number()
    guard number.integerAccuracy == .exact, let integer = number.integer,
      !integer.isNegative, integer.magnitude.bitWidth <= 64,
      let result = T(exactly: integer.magnitude.uint64)
    else {
      throw error("value must be a whole number, between 0 and \(T.max) inclusive")
    }
    return result
  }

  func decodeDouble() throws -> Double {
    let (double, accuracy) = try number().double
    // Allow truncated precision, but not an infinity that
    // the number does not have.
    if accuracy != .exact && double.isInfinite {
      let max = String(format: "%f", Double.greatestFiniteMagnitude)
      throw error("value must be between -\(max) and \(max) inclusive")
    }
    return double
  }
}

/// The number of cases of a `CaseIterable` coding key type, or `nil`.
private func ctyCodableCaseCount(_ type: Any.Type) -> Int? {
  guard let type = type as? any CaseIterable.Type else { return nil }
  func count<C: CaseIterable>(_: C.Type) -> Int { C.allCases.count }
  return count(type)
}

private struct CtyCodableKeyedDecodingContainer<Key: CodingKey>: KeyedDecodingContainerProtocol {
  enum Kind {
    case map([String: CtyValue])
    case object([String: CtyValue])
    case tuple([CtyValue])
  }

  let decoder: CtyCodableValueDecoder
  let kind: Kind

  var codingPath: [any CodingKey] { decoder.codingPath }

  var allKeys: [Key] {
    switch kind {
    case .map(let elements), .object(let elements):
      elements.keys.sorted().compactMap { Key(stringValue: $0) }
    case .tuple(let elements):
      elements.indices.compactMap { Key(intValue: $0) }
    }
  }

  func contains(_ key: Key) -> Bool {
    decoder.markUsed(key.stringValue)
    switch kind {
    case .map(let elements), .object(let elements):
      return elements[key.stringValue] != nil
    case .tuple(let elements):
      guard let index = key.intValue else { return false }
      return elements.indices.contains(index)
    }
  }

  /// The element of the key, and its path step.
  private func element(_ key: some CodingKey) throws -> (CtyValue, CtyPathStep) {
    decoder.markUsed(key.stringValue)
    switch kind {
    case .map(let elements):
      guard let element = elements[key.stringValue] else {
        throw decoder.error("missing required key \(quoteString(key.stringValue))")
      }
      return (element, .index(.string(key.stringValue)))
    case .object(let elements):
      guard let element = elements[key.stringValue] else {
        throw decoder.error("missing required attribute \(quoteString(key.stringValue))")
      }
      return (element, .attribute(key.stringValue))
    case .tuple(let elements):
      guard let index = key.intValue, elements.indices.contains(index) else {
        throw decoder.error("a tuple has no element for \(quoteString(key.stringValue))")
      }
      return (elements[index], .index(.number(index)))
    }
  }

  func decodeNil(forKey key: Key) throws -> Bool {
    try element(key).0.isNull
  }

  func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T {
    let (element, step) = try element(key)
    return try decoder.unbox(type, element, step: step, key: key)
  }

  func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type, forKey key: Key)
    throws -> KeyedDecodingContainer<NestedKey>
  {
    let (element, step) = try element(key)
    return try decoder.child(element, step: step, key: key).container(keyedBy: type)
  }

  func nestedUnkeyedContainer(forKey key: Key) throws -> any UnkeyedDecodingContainer {
    let (element, step) = try element(key)
    return try decoder.child(element, step: step, key: key).unkeyedContainer()
  }

  func superDecoder() throws -> any Decoder {
    try child(CtyCodableCodingKey.super)
  }

  func superDecoder(forKey key: Key) throws -> any Decoder {
    try child(key)
  }

  private func child(_ key: some CodingKey) throws -> any Decoder {
    let (element, step) = try element(key)
    return decoder.child(element, step: step, key: key)
  }
}

private struct CtyCodableUnkeyedDecodingContainer: UnkeyedDecodingContainer {
  let decoder: CtyCodableValueDecoder
  let elements: [CtyValue]
  /// Whether the value is a set, whose elements have no path step.
  let isSet: Bool
  private(set) var currentIndex = 0

  init(decoder: CtyCodableValueDecoder, elements: [CtyValue], isSet: Bool) {
    self.decoder = decoder
    self.elements = elements
    self.isSet = isSet
  }

  var codingPath: [any CodingKey] { decoder.codingPath }
  var count: Int? { elements.count }
  var isAtEnd: Bool { currentIndex >= elements.count }

  private var key: CtyCodableCodingKey { CtyCodableCodingKey(intValue: currentIndex) }
  private var step: CtyPathStep? { isSet ? nil : .index(.number(currentIndex)) }

  /// The current element.
  private func current() throws -> CtyValue {
    guard !isAtEnd else {
      throw decoder.error("a list of more than \(elements.count) elements is required")
    }
    return elements[currentIndex]
  }

  mutating func decodeNil() throws -> Bool {
    guard try current().isNull else { return false }
    currentIndex += 1
    return true
  }

  mutating func decode<T: Decodable>(_ type: T.Type) throws -> T {
    let result = try decoder.unbox(type, try current(), step: step, key: key)
    currentIndex += 1
    return result
  }

  mutating func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type) throws
    -> KeyedDecodingContainer<NestedKey>
  {
    let result = try decoder.child(try current(), step: step, key: key).container(keyedBy: type)
    currentIndex += 1
    return result
  }

  mutating func nestedUnkeyedContainer() throws -> any UnkeyedDecodingContainer {
    let result = try decoder.child(try current(), step: step, key: key).unkeyedContainer()
    currentIndex += 1
    return result
  }

  mutating func superDecoder() throws -> any Decoder {
    let result = decoder.child(try current(), step: step, key: key)
    currentIndex += 1
    return result
  }
}

private struct CtyCodableSingleValueDecodingContainer: SingleValueDecodingContainer {
  let decoder: CtyCodableValueDecoder

  var codingPath: [any CodingKey] { decoder.codingPath }

  func decodeNil() -> Bool { decoder.value.isNull }
  func decode(_ type: Bool.Type) throws -> Bool { try decoder.decodeBool() }
  func decode(_ type: String.Type) throws -> String { try decoder.decodeString() }
  func decode(_ type: Double.Type) throws -> Double { try decoder.decodeDouble() }
  func decode(_ type: Float.Type) throws -> Float { Float(try decoder.decodeDouble()) }
  func decode(_ type: Int.Type) throws -> Int { try decoder.decodeInteger(type) }
  func decode(_ type: Int8.Type) throws -> Int8 { try decoder.decodeInteger(type) }
  func decode(_ type: Int16.Type) throws -> Int16 { try decoder.decodeInteger(type) }
  func decode(_ type: Int32.Type) throws -> Int32 { try decoder.decodeInteger(type) }
  func decode(_ type: Int64.Type) throws -> Int64 { try decoder.decodeInteger(type) }
  func decode(_ type: UInt.Type) throws -> UInt { try decoder.decodeInteger(type) }
  func decode(_ type: UInt8.Type) throws -> UInt8 { try decoder.decodeInteger(type) }
  func decode(_ type: UInt16.Type) throws -> UInt16 { try decoder.decodeInteger(type) }
  func decode(_ type: UInt32.Type) throws -> UInt32 { try decoder.decodeInteger(type) }
  func decode(_ type: UInt64.Type) throws -> UInt64 { try decoder.decodeInteger(type) }

  func decode<T: Decodable>(_ type: T.Type) throws -> T {
    try decoder.context.unbox(
      type, from: decoder.value, path: decoder.path, codingPath: decoder.codingPath,
      depth: decoder.depth + 1)
  }
}
