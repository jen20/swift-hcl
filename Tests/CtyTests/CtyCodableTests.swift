// Tests of the Codable bridge: its error messages and paths, and the
// parts that the other tests do not cover. The messages are those that
// go-cty gives.

import Cty
import Foundation
import Testing

/// The error as the convert tests print it: the path, then the message.
private func errorString(_ body: () throws -> Void) -> String? {
  do {
    try body()
    return nil
  } catch {
    return errorStringForTesting(error)
  }
}

private struct Person: Codable, Equatable {
  var name: String
  var age: Int
  var nickname: String?
}

/// A type that contains itself.
private struct Tree: Codable {
  var children: [Tree]
}

private class Animal: Codable {
  let name: String
  init(name: String) { self.name = name }
}

/// A subclass whose coding keys have no `super`.
private final class Dog: Animal {
  let breed: String

  private enum CodingKeys: String, CodingKey { case breed }

  init(name: String, breed: String) {
    self.breed = breed
    super.init(name: name)
  }

  required init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    breed = try container.decode(String.self, forKey: .breed)
    try super.init(from: container.superDecoder())
  }

  override func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(breed, forKey: .breed)
    try super.encode(to: container.superEncoder())
  }
}

private enum Color: String, Codable {
  case red
  case green
}

struct CtyCodableTests {
  @Test func encodeErrors() {
    let encoder = CtyValueEncoder()
    #expect(
      errorString { _ = try encoder.encode("hello", as: .bool) }
        == "can't convert Swift String to bool")
    #expect(
      errorString { _ = try encoder.encode([1, 2], as: .number) }
        == "can't convert Swift Array<Int> to number")
    #expect(
      errorString { _ = try encoder.encode(["a": 1], as: .list(.number)) }
        == "can't convert Swift Dictionary<String, Int> to list(number)")
    #expect(
      errorString { _ = try encoder.encode([1: 1], as: .map(.number)) }
        == "can't convert Swift dictionary with key type Int; key type must be string")
    #expect(
      errorString { _ = try encoder.encode(Person(name: "a", age: 1), as: .map(.string)) }
        == "can't convert Swift Person to map(string)")
    #expect(
      errorString { _ = try encoder.encode(["a", "b"], as: .tuple([.string])) }
        == "wrong number of elements 2; need 1")
    #expect(
      errorString { _ = try encoder.encode(Person(name: "a", age: 1), as: .tuple([.string])) }
        == "the value has 2 fields, but the tuple type has 1 elements")
    #expect(
      errorString { _ = try encoder.encode(1, as: .dynamic) }
        == "can't convert Swift Int dynamically; only CtyValue allowed")
    #expect(
      errorString { _ = try encoder.encode(CtyValue.string("x"), as: .number) }
        == "unsuitable value: a number is required")
    #expect(
      errorString { _ = try encoder.encode("x", as: codableCapsuleType1) }
        == "value of type String not compatible with capsule type 1"
    )
  }

  @Test func encodeErrorPaths() {
    let encoder = CtyValueEncoder()
    #expect(
      errorString {
        _ = try encoder.encode(
          ["a": Person(name: "x", age: 1)], as: .map(.object(["age": .string])))
      } == #"[cty.StringVal("a")].age: can't convert Swift Int to string"#)
    #expect(
      errorString { _ = try encoder.encode([[1], [2, 3]], as: .list(.list(.string))) }
        == "[cty.NumberIntVal(0)][cty.NumberIntVal(0)]: can't convert Swift Int to string")
  }

  @Test func encodeCollectionsOfValuesOfDifferentTypes() {
    let encoder = CtyValueEncoder()
    let values = [CtyValue.number(1), .string("a")]
    #expect(
      errorString { _ = try encoder.encode(values, as: .list(.dynamic)) }
        == "inconsistent list element types (number then string)")
    #expect(
      errorString { _ = try encoder.encode(values, as: .set(.dynamic)) }
        == "inconsistent set element types (number then string)")
    #expect(
      errorString {
        _ = try encoder.encode(["a": values[0], "b": values[1]], as: .map(.dynamic))
      } == "inconsistent map element types (number then string)")
  }

  @Test func encodeEmptyCollections() throws {
    let encoder = CtyValueEncoder()
    #expect(try encoder.encode([Int](), as: .list(.number)) == .emptyList(of: .number))
    #expect(try encoder.encode([Int](), as: .set(.number)) == .emptySet(of: .number))
    #expect(try encoder.encode([String: Int](), as: .map(.number)) == .emptyMap(of: .number))
    #expect(
      try encoder.encode([CtyValue](), as: .list(.dynamic))
        == .emptyList(of: .dynamic))
  }

  @Test func encodeObjectFromStruct() throws {
    let type = try CtyType.implied(by: Person.self)
    #expect(type == .object(["name": .string, "age": .number, "nickname": .string]))
    let value = try CtyValueEncoder().encode(Person(name: "Ann", age: 30), as: type)
    #expect(
      value == .object(["name": .string("Ann"), "age": .number(30), "nickname": .null(.string)]))
    #expect(try CtyValueDecoder().decode(Person.self, from: value) == Person(name: "Ann", age: 30))
  }

  @Test func encodeConvertsPassthroughValues() throws {
    let value = try CtyValueEncoder().encode(["a": CtyValue.number(1)], as: .map(.string))
    #expect(try value == .map(["a": .string("1")]))
  }

  @Test func decodeErrors() {
    let decoder = CtyValueDecoder()
    #expect(
      errorString { _ = try decoder.decode(Bool.self, from: .string("x")) }
        == "bool value is required")
    #expect(
      errorString { _ = try decoder.decode(String.self, from: .number(1)) }
        == "string value is required")
    #expect(
      errorString { _ = try decoder.decode(Int.self, from: .true) } == "number value is required")
    #expect(
      errorString { _ = try decoder.decode([Int].self, from: .number(1)) }
        == "list or set value is required")
    #expect(
      errorString { _ = try decoder.decode([String: Int].self, from: .emptyObject) }
        == "map or object value is required")
    #expect(
      errorString { _ = try decoder.decode(Person.self, from: .map(["name": .string("x")])) }
        == "object or tuple value is required")
    #expect(
      errorString { _ = try decoder.decode(CodableEmpty.self, from: .list([.true])) }
        == "object or tuple value is required")
    #expect(
      errorString { _ = try decoder.decode(String.self, from: .null(.string)) }
        == "null value is not allowed")
    #expect(
      errorString { _ = try decoder.decode([Int].self, from: .null(.list(.number))) }
        == "null value is not allowed")
    #expect(
      errorString { _ = try decoder.decode(String?.self, from: .unknown(.string)) }
        == "value must be known")
    #expect(
      errorString {
        _ = try decoder.decode(String.self, from: .capsule(.capsule("x", Int.self), 1))
      }
        == "incorrect type x")
  }

  @Test func decodeMarkedValues() throws {
    // go-cty panics on a known marked value. The decoder throws the
    // message of that panic at the path of the value. A marked null or
    // unknown value gives the same result as in go-cty, and a cty.Value
    // target takes the value as it is.
    let decoder = CtyValueDecoder()
    let marked = "value is marked, so must be unmarked first"
    #expect(
      errorString { _ = try decoder.decode(String.self, from: CtyValue.string("x").marked("m")) }
        == marked)
    #expect(
      errorString {
        _ = try decoder.decode(
          Person.self,
          from: .object([
            "name": CtyValue.string("x").marked("m"), "age": .number(1), "nickname": .null(.string),
          ]))
      } == ".name: \(marked)")
    #expect(
      errorString {
        _ = try decoder.decode(
          [Int].self, from: .list([.number(1), CtyValue.number(2).marked("m")]))
      }
        == "[cty.NumberIntVal(1)]: \(marked)")
    #expect(
      errorString {
        _ = try decoder.decode([Int].self, from: CtyValue.list([.number(1)]).marked("m"))
      } == marked)
    #expect(try decoder.decode(String?.self, from: CtyValue.null(.string).marked("m")) == nil)
    #expect(
      errorString {
        _ = try decoder.decode(String.self, from: CtyValue.unknown(.string).marked("m"))
      }
        == "value must be known")
    let value = CtyValue.string("x").marked("m")
    #expect(try decoder.decode(CtyValue.self, from: value) == value)
  }

  @Test func decodeNumberRanges() throws {
    let decoder = CtyValueDecoder()
    #expect(try decoder.decode(Int8.self, from: .number(-128)) == -128)
    #expect(
      errorString { _ = try decoder.decode(Int8.self, from: .number(128)) }
        == "value must be a whole number, between -128 and 127")
    #expect(
      errorString { _ = try decoder.decode(Int.self, from: .number(1.5)) }
        == "value must be a whole number, between -9223372036854775808 and 9223372036854775807")
    #expect(try decoder.decode(UInt64.self, from: .number(UInt64.max)) == UInt64.max)
    #expect(
      errorString { _ = try decoder.decode(UInt8.self, from: .number(-1)) }
        == "value must be a whole number, between 0 and 255 inclusive")
    #expect(
      errorString { _ = try decoder.decode(UInt8.self, from: .number(256)) }
        == "value must be a whole number, between 0 and 255 inclusive")
    #expect(try decoder.decode(Double.self, from: .number(parsing: "0.1")) == 0.1)
    #expect(try decoder.decode(Double.self, from: .positiveInfinity) == .infinity)
    let max = String(format: "%f", Double.greatestFiniteMagnitude)
    #expect(
      errorString { _ = try decoder.decode(Double.self, from: try .number(parsing: "1e400")) }
        == "value must be between -\(max) and \(max) inclusive")
    #expect(
      try decoder.decode(Decimal.self, from: .number(parsing: "12.25"))
        == Decimal(string: "12.25"))
  }

  @Test func decodeObjectAttributes() throws {
    let decoder = CtyValueDecoder()
    #expect(
      errorString { _ = try decoder.decode(Person.self, from: .object(["name": .string("x")])) }
        == #"missing required attribute "age""#)
    #expect(
      errorString {
        _ = try decoder.decode(
          Person.self, from: .object(["name": .string("x"), "age": .number(1), "pet": .true]))
      } == #".pet: unsupported attribute "pet""#)
    #expect(
      errorString { _ = try decoder.decode(CodableEmpty.self, from: .object(["a": .true])) }
        == #".a: unsupported attribute "a""#)
    #expect(
      errorString {
        _ = try decoder.decode(
          [String: Person].self,
          from: .map(["p": .object(["name": .string("x"), "age": .string("old")])]))
      } == #"[cty.StringVal("p")].age: number value is required"#)
    #expect(
      try decoder.decode(
        Person.self,
        from: .object(["name": .string("x"), "age": .number(2), "nickname": .null(.string)]))
        == Person(name: "x", age: 2))
  }

  @Test func decodeTuples() throws {
    let decoder = CtyValueDecoder()
    #expect(
      try decoder.decode([CodableScalar].self, from: .tuple([.number(1), .string("a")]))
        == [.int(1), .string("a")])
    #expect(
      errorString {
        _ = try decoder.decode(CodableTupleStruct.self, from: .tuple([.string("a")]))
      } == #"a tuple has no element for "number""#)
    #expect(
      errorString { _ = try decoder.decode(CodableEmpty.self, from: .tuple([.true])) }
        == "a tuple of 0 elements is required")
  }

  @Test func decodeSetsAndCapsules() throws {
    let decoder = CtyValueDecoder()
    #expect(
      try decoder.decode(Set<String>.self, from: .set([.string("a"), .string("b")]))
        == ["a", "b"])
    #expect(
      errorString {
        _ = try decoder.decode(
          CodableCapsuleNative.self,
          from: .capsule(.capsule("other", Int.self), 1))
      } == "incorrect type other")
    #expect(
      try decoder.decode(CodableCapsuleNative?.self, from: .null(codableCapsuleType1)) == nil)
  }

  @Test func decodeCtyValueOptional() throws {
    // A null value decodes to itself, not to nil, for an optional CtyValue.
    #expect(
      try CtyValueDecoder().decode(CtyValue?.self, from: .null(.string)) == .null(.string))
  }

  @Test func impliedTypes() throws {
    #expect(try CtyType.implied(by: Set<Int>.self) == .set(.number))
    #expect(try CtyType.implied(by: [String: CtyValue].self) == .map(.dynamic))
    #expect(try CtyType.implied(by: Decimal.self) == .number)
    #expect(
      errorString { _ = try CtyType.implied(by: [Int: String].self) }
        == "no cty type for Dictionary<Int, String> (its keys are not strings)")
    #expect(
      errorString { _ = try CtyType.implied(by: Tree.self) }
        == ".children[cty.UnknownVal(cty.Number)]: no cty type for Tree (it contains itself)")
    #expect(
      errorString { _ = try CtyType.implied(by: CodableEmpty.self) }
        == "no cty type for CodableEmpty (it decodes nothing)")
    #expect(
      errorString { _ = try CtyType.implied(by: Color.self) }?
        .hasPrefix("no cty type for Color (its init(from:) failed: ") == true)
  }

  @Test func ctyValueCodableNeedsTheBridge() {
    #expect(throws: EncodingError.self) { try JSONEncoder().encode([CtyValue.true]) }
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode([CtyValue].self, from: Data("[true]".utf8))
    }
  }

  @Test func decodeOfADeeplyNestedValue() throws {
    // A Swift type that contains itself takes the value as deep as it is.
    var value = CtyValue.emptyList(of: .emptyObject)
    for _ in 0..<100_000 {
      value = try .list([.object(["children": value])])
    }
    let error = errorString { _ = try CtyValueDecoder().decode([Tree].self, from: value) }
    #expect(error?.hasSuffix("value is nested more than 128 levels deep") == true)

    // A CtyValue takes the value as it is.
    #expect(try CtyValueDecoder().decode(CtyValue.self, from: value) == value)
  }

  @Test func decodeAtTheMaximumDepthOnASmallStack() async throws {
    var value = CtyValue.emptyList(of: .emptyObject)
    // Each level is two levels of Swift types: an array and a Tree. The
    // innermost array is at depth 128, the maximum.
    for _ in 0..<64 {
      value = try .list([.object(["children": value])])
    }
    let decoded = try await withCheckedThrowingContinuation {
      (continuation: CheckedContinuation<Int, any Error>) in
      let thread = Thread { [value] in
        continuation.resume(
          with: Result { try CtyValueDecoder().decode([Tree].self, from: value).count })
      }
      thread.stackSize = 512 * 1024
      thread.start()
    }
    #expect(decoded == 1)
  }

  @Test func subclassWithASuperDecoder() throws {
    let pet = Dog(name: "Rex", breed: "collie")
    let type = try CtyType.implied(by: Dog.self)
    #expect(type == .object(["breed": .string, "super": .object(["name": .string])]))

    let value = CtyValue.object([
      "breed": .string("collie"), "super": .object(["name": .string("Rex")]),
    ])
    #expect(try CtyValueEncoder().encode(pet, as: type) == value)
    let decoded = try CtyValueDecoder().decode(Dog.self, from: value)
    #expect(decoded.name == "Rex" && decoded.breed == "collie")

    #expect(
      errorString {
        _ = try CtyValueDecoder().decode(Dog.self, from: .object(["breed": .string("collie")]))
      } != nil)
  }
}
