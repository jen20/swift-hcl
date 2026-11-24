// Tests of the constructors, null values, element iteration and reads of
// values. The expected behavior is that of go-cty.

import Cty
import Testing

@Suite struct ValueTests {
  @Test func boolValues() {
    #expect(CtyValue.bool(true) == .true)
    #expect(CtyValue.bool(false) == .false)
    #expect(CtyValue.true != .false)
    #expect(CtyValue.true.type == .bool)
    #expect(CtyValue.true.boolValue)
    #expect(!CtyValue.false.boolValue)
  }

  @Test func stringValues() {
    let value = CtyValue.string("hello")
    #expect(value.type == .string)
    #expect(value.stringValue == "hello")
    #expect(value == .string("hello"))
    #expect(value != .string("world"))
  }

  // cty.StringVal normalizes to NFC.
  @Test func stringsAreInNormalizationFormC() {
    let decomposed = "e\u{0301}"
    let value = CtyValue.string(decomposed)
    #expect(Array(value.stringValue.unicodeScalars) == ["\u{00E9}"])
    #expect(value == .string("\u{00E9}"))
    #expect(Array(CtyValue.normalizedString(decomposed).unicodeScalars) == ["\u{00E9}"])
    #expect(Array(CtyValue.normalizedString("\u{212B}").unicodeScalars) == ["\u{00C5}"])
  }

  @Test(arguments: [CtyType.string, .number, .bool, .dynamic])
  func nullValues(type: CtyType) {
    let value = CtyValue.null(type)
    #expect(value.type == type)
    #expect(value.isNull)
    #expect(value.isKnown)
    #expect(value.isWhollyKnown)
    #expect(value.hasWhollyKnownType)
    #expect(value == .null(type))
  }

  @Test func knownValues() {
    for value in [CtyValue.true, .zero, .string("x"), .positiveInfinity] {
      #expect(!value.isNull)
      #expect(value.isKnown)
      #expect(value.isWhollyKnown)
      #expect(value.hasWhollyKnownType)
    }
  }

  @Test func valuesOfDifferentTypesAreNotEqual() {
    #expect(CtyValue.null(.string) != .null(.number))
    #expect(CtyValue.string("1") != .number(1))
    #expect(CtyValue.null(.string) != .string(""))
    #expect(CtyValue.null(.bool) != .false)
  }

  @Test func listValues() throws {
    let list = try CtyValue.list([.string("a"), .string("b")])
    #expect(list.type == .list(.string))
    #expect(list.elementCount == 2)
    #expect(list.arrayValue == [.string("a"), .string("b")])
    #expect(list.elements.map(\.key) == [.number(0), .number(1)])
    #expect(list.elements.map(\.value) == [.string("a"), .string("b")])
    #expect(list.canIterateElements)
    #expect(try list == .list([.string("a"), .string("b")]))
    #expect(try list != .list([.string("b"), .string("a")]))
    #expect(try list != .list([.string("a")]))
    #expect(CtyValue.emptyList(of: .string) == .emptyList(of: .string))
    #expect(CtyValue.emptyList(of: .string) != .emptyList(of: .number))
    #expect(CtyValue.emptyList(of: .string).arrayValue.isEmpty)
    // A null element takes the element type of the list.
    let withNull = try CtyValue.list([.null(.dynamic), .string("a")])
    #expect(withNull.type == .list(.string))
    #expect(withNull.arrayValue[0] == .null(.string))
  }

  @Test func mapValues() throws {
    let map = try CtyValue.map(["b": .number(2), "a": .number(1)])
    #expect(map.type == .map(.number))
    #expect(map.elementCount == 2)
    // Elements come in the order of their keys.
    #expect(map.elements.map(\.key) == [.string("a"), .string("b")])
    #expect(map.dictionaryValue == ["a": .number(1), "b": .number(2)])
    #expect(try map == .map(["a": .number(1), "b": .number(2)]))
    #expect(try map != .map(["a": .number(1), "c": .number(2)]))
    // Keys are normalized.
    #expect(try CtyValue.map(["he\u{0301}llo": .true]) == .map(["h\u{00e9}llo": .true]))
    #expect(CtyValue.emptyMap(of: .bool).type == .map(.bool))
  }

  @Test func setValues() throws {
    let set = try CtyValue.set([.string("b"), .string("a"), .string("b")])
    #expect(set.type == .set(.string))
    #expect(set.elementCount == 2)
    // Strings sort in order.
    #expect(set.arrayValue == [.string("a"), .string("b")])
    #expect(set.elements.map(\.key) == [.string("a"), .string("b")])
    #expect(try set == .set([.string("a"), .string("b")]))
    #expect(try set != .set([.string("a")]))
    #expect(set.contains(.string("a")) == .true)
    #expect(set.contains(.string("c")) == .false)
    #expect(set.contains(.number(1)) == .false)
    #expect(
      try CtyValue.set([.number(1), .number(0), .number(-5)]).arrayValue == [
        .number(-5), .zero, .number(1),
      ])
    #expect(try CtyValue.set([CtyValue.true, .false]).arrayValue == [.false, .true])
    // Numbers that are equal are one element.
    #expect(try CtyValue.set([.number(1), .number(1.0), .number(parsing: "1")]).elementCount == 1)
    #expect(CtyValue.emptySet(of: .string).elementCount == 0)
  }

  @Test func valueSets() throws {
    var set = CtyValueSet(elementType: .string)
    set.insert(.string("a"))
    set.insert(.string("b"))
    set.insert(.string("a"))
    #expect(set.count == 2)
    #expect(set.contains(.string("a")))
    set.remove(.string("a"))
    #expect(!set.contains(.string("a")))
    #expect(set.elementType == .string)
    let other = CtyValueSet(elementType: .string, values: [.string("b"), .string("c")])
    #expect(Array(set.union(other)) == [.string("b"), .string("c")])
    #expect(Array(set.intersection(other)) == [.string("b")])
    #expect(Array(other.subtracting(set)) == [.string("c")])
    #expect(Array(set.symmetricDifference(other)) == [.string("c")])
    #expect(try CtyValue.set(other) == .set([.string("c"), .string("b")]))
    #expect(try CtyValue.list([.string("x"), .string("x")]).setValue.count == 1)
  }

  @Test func objectValues() {
    let object = CtyValue.object(["name": .string("Ermintrude"), "age": .number(54)])
    #expect(object.type == .object(["name": .string, "age": .number]))
    #expect(object.elementCount == 2)
    #expect(object.elements.map(\.key) == [.string("age"), .string("name")])
    #expect(object.dictionaryValue == ["name": .string("Ermintrude"), "age": .number(54)])
    #expect(object == .object(["age": .number(54), "name": .string("Ermintrude")]))
    #expect(object != .object(["age": .number(55), "name": .string("Ermintrude")]))
    #expect(CtyValue.emptyObject == .object([:]))
    #expect(CtyValue.emptyObject.type == .emptyObject)
  }

  @Test func tupleValues() {
    let tuple = CtyValue.tuple([.string("a"), .number(1)])
    #expect(tuple.type == .tuple([.string, .number]))
    #expect(tuple.elementCount == 2)
    #expect(tuple.arrayValue == [.string("a"), .number(1)])
    #expect(tuple.elements.map(\.key) == [.number(0), .number(1)])
    #expect(tuple != .tuple([.string("a"), .number(2)]))
    #expect(CtyValue.emptyTuple == .tuple([]))
    #expect(CtyValue.emptyTuple.type == .emptyTuple)
  }

  @Test func primitiveValuesCannotIterate() {
    #expect(!CtyValue.string("a").canIterateElements)
    #expect(!CtyValue.true.canIterateElements)
  }

  @Test func nullCompoundValues() throws {
    let null = CtyValue.null(.list(.string))
    #expect(null.isNull)
    #expect(null.canIterateElements)
    #expect(null != .emptyList(of: .string))
    #expect(try CtyValue.list([.null(.string)]).isWhollyKnown)
  }

  // The release of a value does not recurse.
  @Test func releaseOfADeeplyNestedList() throws {
    var value = CtyValue.string("deep")
    for _ in 0..<100_000 {
      value = try .list([value])
    }
    #expect(value.type.isListType)
    value = .true
    #expect(value == .true)
  }

  // Operations on values nested deeper than a recursive
  // walk can handle.
  @Test func deeplyNestedValues() throws {
    var a = CtyValue.string("deep")
    var b = CtyValue.string("deep")
    for i in 0..<100_000 {
      a = try i % 2 == 0 ? .list([a]) : .object(["a": a])
      b = try i % 2 == 0 ? .list([b]) : .object(["a": b])
    }
    #expect(a == b)
    #expect(a.isWhollyKnown)
    #expect(a.hasWhollyKnownType)
    let set = try CtyValue.set([a, b])
    #expect(set.elementCount == 1)
  }
}
