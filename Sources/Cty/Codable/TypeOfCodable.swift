// A tracing decoder runs the `init(from:)` of the type and records what it
// asks for: a primitive, a keyed container and its keys, or an unkeyed
// container and its element. It gives the initializer `false`, `0` and `""`
// for the primitives, one element for an unkeyed container, and one key for
// a dictionary.

import Foundation

extension CtyType {
  /// The cty type that suits the Swift type, for a conversion with
  /// ``CtyValueEncoder`` or ``CtyValueDecoder``.
  ///
  /// The type comes from what the `init(from:)` of the Swift type asks
  /// for:
  ///
  /// - `Bool` gives bool, the Swift integers, floats and `Decimal` give
  ///   number, and `String` gives string.
  /// - An optional gives the type of its wrapped type.
  /// - An `Array` gives a list type and a `Set` gives a set type.
  ///   A `Dictionary` with `String` keys gives a map type.
  /// - A type that decodes from a keyed container, such as a struct, gives
  ///   an object type, with an attribute for each key that it decodes.
  /// - ``CtyValue`` gives the dynamic type.
  ///
  /// The result never has a capsule type, because the Swift type does not
  /// tell which capsule types the program uses.
  ///
  /// To find the keys, the function runs the `init(from:)` of each type
  /// with `false`, `0` and `""` for the primitives and one element for each
  /// collection. A type whose initializer rejects these values, such as an
  /// enumeration with no case for `""`, has no implied type.
  ///
  /// - Throws: A ``CtyPathError`` if a type in the Swift type has no cty
  ///   type, such as a dictionary with keys that are not strings, or a type
  ///   that contains itself.
  public static func implied<T: Decodable>(by type: T.Type) throws -> CtyType {
    try CtyCodableTypeTracer().trace(type, path: CtyPath()).type
  }
}

/// Runs the `init(from:)` of Swift types to find their cty types.
///
/// It is a class because the decoders of nested types share its record of the
/// types in progress.
final class CtyCodableTypeTracer {
  /// The types that the tracer is in, to find a type that contains itself.
  private var stack: [ObjectIdentifier] = []

  /// The cty type of the Swift type, and the value that the tracer made.
  func trace<T: Decodable>(_ type: T.Type, path: CtyPath) throws -> (type: CtyType, value: T) {
    if T.self == CtyValue.self { return (.dynamic, CtyValue.dynamic as! T) }
    if T.self == Decimal.self { return (.number, Decimal(0) as! T) }

    let name = ctyCodableTypeName(T.self)
    let id = ObjectIdentifier(T.self)
    guard !stack.contains(id) else {
      throw CtyPathError(path: path, message: "no cty type for \(name) (it contains itself)")
    }

    let dictionaryType = T.self as? any CtyCodableDictionary.Type
    if let dictionaryType, !dictionaryType.ctyCodableHasStringKeys {
      throw CtyPathError(path: path, message: "no cty type for \(name) (its keys are not strings)")
    }

    stack.append(id)
    defer { stack.removeLast() }

    let shape = CtyCodableTraceShape()
    let decoder = CtyCodableTraceDecoder(tracer: self, shape: shape, path: path)
    let value: T
    do {
      value = try T(from: decoder)
    } catch let error as CtyPathError {
      throw error
    } catch {
      throw CtyPathError(
        path: path, message: "no cty type for \(name) (its init(from:) failed: \(error))")
    }
    let resolved = try shape.resolve(
      name: name, path: path, isDictionary: dictionaryType != nil,
      isSet: T.self is any CtyCodableSet.Type)
    return (resolved, value)
  }
}

/// What a tracing decoder recorded.
///
/// It is a class because the decoder and its containers record into one shape.
final class CtyCodableTraceShape {
  enum Kind {
    case unset
    case type(CtyType)
    /// The keys in the order of the first request, and their shapes.
    case keyed([(String, CtyCodableTraceShape)])
    case unkeyed(CtyCodableTraceShape?)
  }

  var kind = Kind.unset

  /// The shape of a key, which the first request makes.
  func attribute(_ name: String) -> CtyCodableTraceShape {
    guard case .keyed(var attributes) = kind else { preconditionFailure("not keyed") }
    if let (_, shape) = attributes.first(where: { $0.0 == name }) { return shape }
    let shape = CtyCodableTraceShape()
    attributes.append((name, shape))
    kind = .keyed(attributes)
    return shape
  }

  /// The cty type of the shape.
  func resolve(name: String, path: CtyPath, isDictionary: Bool, isSet: Bool) throws -> CtyType {
    switch kind {
    case .unset:
      throw CtyPathError(path: path, message: "no cty type for \(name) (it decodes nothing)")
    case .type(let type):
      return type
    case .keyed(let attributes):
      if isDictionary {
        var path = path
        path.append(.index(.unknown(.string)))
        guard let (_, element) = attributes.first else {
          throw CtyPathError(path: path, message: "no cty type for \(name) (no element type)")
        }
        return .map(try element.resolve(name: name, path: path, isDictionary: false, isSet: false))
      }
      guard !attributes.isEmpty else {
        throw CtyPathError(path: path, message: "no cty type for \(name) (it decodes no keys)")
      }
      var types: [String: CtyType] = [:]
      for (key, shape) in attributes where types[key] == nil {
        var path = path
        path.append(.attribute(key))
        types[key] = try shape.resolve(name: name, path: path, isDictionary: false, isSet: false)
      }
      return .object(types)
    case .unkeyed(let element):
      var path = path
      path.append(.index(.unknown(.number)))
      guard let element else {
        throw CtyPathError(path: path, message: "no cty type for \(name) (no element type)")
      }
      let elementType = try element.resolve(
        name: name, path: path, isDictionary: false, isSet: false)
      return isSet ? .set(elementType) : .list(elementType)
    }
  }
}

/// The `Decoder` that records what a Swift type asks for.
///
/// It is a class because the `Decoder` methods are not mutating, and its
/// containers record into it.
private final class CtyCodableTraceDecoder: Decoder {
  let tracer: CtyCodableTypeTracer
  let shape: CtyCodableTraceShape
  let path: CtyPath
  let codingPath: [any CodingKey]

  var userInfo: [CodingUserInfoKey: Any] { [:] }

  init(
    tracer: CtyCodableTypeTracer, shape: CtyCodableTraceShape, path: CtyPath,
    codingPath: [any CodingKey] = []
  ) {
    self.tracer = tracer
    self.shape = shape
    self.path = path
    self.codingPath = codingPath
  }

  func error(_ message: String) -> CtyPathError {
    CtyPathError(path: path, message: message)
  }

  func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
    switch shape.kind {
    case .unset: shape.kind = .keyed([])
    case .keyed: break
    default: throw error("the type asks for more than one kind of container")
    }
    return KeyedDecodingContainer(CtyCodableTraceKeyedContainer<Key>(decoder: self))
  }

  func unkeyedContainer() throws -> any UnkeyedDecodingContainer {
    switch shape.kind {
    case .unset: shape.kind = .unkeyed(nil)
    case .unkeyed: break
    default: throw error("the type asks for more than one kind of container")
    }
    return CtyCodableTraceUnkeyedContainer(decoder: self)
  }

  func singleValueContainer() throws -> any SingleValueDecodingContainer {
    CtyCodableTraceSingleValueContainer(decoder: self)
  }

  /// Traces a type at a path step below this one.
  func trace<T: Decodable>(_ type: T.Type, step: CtyPathStep?, into shape: CtyCodableTraceShape)
    throws -> T
  {
    var path = path
    if let step { path.append(step) }
    let (traced, value) = try tracer.trace(type, path: path)
    if case .unset = shape.kind { shape.kind = .type(traced) }
    return value
  }

  /// A decoder for a nested container.
  func child(_ shape: CtyCodableTraceShape, step: CtyPathStep, key: any CodingKey)
    -> CtyCodableTraceDecoder
  {
    var path = path
    path.append(step)
    return CtyCodableTraceDecoder(
      tracer: tracer, shape: shape, path: path, codingPath: codingPath + [key])
  }
}

private struct CtyCodableTraceSingleValueContainer: SingleValueDecodingContainer {
  let decoder: CtyCodableTraceDecoder

  var codingPath: [any CodingKey] { decoder.codingPath }

  func decodeNil() -> Bool { false }

  private func probe<T: CtyCodablePrimitive>(_ type: T.Type) -> T {
    if case .unset = decoder.shape.kind { decoder.shape.kind = .type(T.impliedCtyType) }
    return T.probe
  }

  func decode(_ type: Bool.Type) -> Bool { probe(type) }
  func decode(_ type: String.Type) -> String { probe(type) }
  func decode(_ type: Double.Type) -> Double { probe(type) }
  func decode(_ type: Float.Type) -> Float { probe(type) }
  func decode(_ type: Int.Type) -> Int { probe(type) }
  func decode(_ type: Int8.Type) -> Int8 { probe(type) }
  func decode(_ type: Int16.Type) -> Int16 { probe(type) }
  func decode(_ type: Int32.Type) -> Int32 { probe(type) }
  func decode(_ type: Int64.Type) -> Int64 { probe(type) }
  func decode(_ type: UInt.Type) -> UInt { probe(type) }
  func decode(_ type: UInt8.Type) -> UInt8 { probe(type) }
  func decode(_ type: UInt16.Type) -> UInt16 { probe(type) }
  func decode(_ type: UInt32.Type) -> UInt32 { probe(type) }
  func decode(_ type: UInt64.Type) -> UInt64 { probe(type) }

  func decode<T: Decodable>(_ type: T.Type) throws -> T {
    try decoder.trace(type, step: nil, into: decoder.shape)
  }
}

private struct CtyCodableTraceKeyedContainer<Key: CodingKey>: KeyedDecodingContainerProtocol {
  let decoder: CtyCodableTraceDecoder

  var codingPath: [any CodingKey] { decoder.codingPath }

  /// One key, for a dictionary, which decodes the keys that it finds.
  var allKeys: [Key] { Key(stringValue: "").map { [$0] } ?? [] }

  func contains(_ key: Key) -> Bool { true }
  func decodeNil(forKey key: Key) -> Bool { false }

  /// The path step of a key: an attribute, or any key of a map.
  private func step(_ key: some CodingKey) -> CtyPathStep {
    key.stringValue.isEmpty ? .index(.unknown(.string)) : .attribute(key.stringValue)
  }

  func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T {
    try decoder.trace(type, step: step(key), into: decoder.shape.attribute(key.stringValue))
  }

  func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type, forKey key: Key)
    throws -> KeyedDecodingContainer<NestedKey>
  {
    try decoder.child(decoder.shape.attribute(key.stringValue), step: step(key), key: key)
      .container(keyedBy: type)
  }

  func nestedUnkeyedContainer(forKey key: Key) throws -> any UnkeyedDecodingContainer {
    try decoder.child(decoder.shape.attribute(key.stringValue), step: step(key), key: key)
      .unkeyedContainer()
  }

  func superDecoder() throws -> any Decoder {
    child(CtyCodableCodingKey.super)
  }

  func superDecoder(forKey key: Key) throws -> any Decoder {
    child(key)
  }

  private func child(_ key: some CodingKey) -> any Decoder {
    decoder.child(decoder.shape.attribute(key.stringValue), step: step(key), key: key)
  }
}

private struct CtyCodableTraceUnkeyedContainer: UnkeyedDecodingContainer {
  let decoder: CtyCodableTraceDecoder
  private(set) var currentIndex = 0

  init(decoder: CtyCodableTraceDecoder) {
    self.decoder = decoder
  }

  var codingPath: [any CodingKey] { decoder.codingPath }
  var count: Int? { nil }
  var isAtEnd: Bool { currentIndex > 0 }

  /// The shape of the element, which the first request makes.
  private var element: CtyCodableTraceShape {
    if case .unkeyed(let element?) = decoder.shape.kind { return element }
    let element = CtyCodableTraceShape()
    decoder.shape.kind = .unkeyed(element)
    return element
  }

  private var key: CtyCodableCodingKey { CtyCodableCodingKey(intValue: currentIndex) }

  mutating func decodeNil() -> Bool { false }

  mutating func decode<T: Decodable>(_ type: T.Type) throws -> T {
    let result = try decoder.trace(type, step: .index(.unknown(.number)), into: element)
    currentIndex += 1
    return result
  }

  mutating func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type) throws
    -> KeyedDecodingContainer<NestedKey>
  {
    let result = try decoder.child(element, step: .index(.unknown(.number)), key: key)
      .container(keyedBy: type)
    currentIndex += 1
    return result
  }

  mutating func nestedUnkeyedContainer() throws -> any UnkeyedDecodingContainer {
    let result = try decoder.child(element, step: .index(.unknown(.number)), key: key)
      .unkeyedContainer()
    currentIndex += 1
    return result
  }

  mutating func superDecoder() throws -> any Decoder {
    let result = decoder.child(element, step: .index(.unknown(.number)), key: key)
    currentIndex += 1
    return result
  }
}
