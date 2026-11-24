import Cty
import Testing

@Suite struct CollectionInitTests {
  @Test func emptyListHasTheElementType() throws {
    let list = try CtyValue.list(of: .string, [])
    #expect(list == .emptyList(of: .string))
  }

  @Test func listHasTheElementsInOrder() throws {
    let list = try CtyValue.list(of: .string, [.string("a"), .string("b")])
    #expect(list.type == .list(.string))
    #expect(list.arrayValue == [.string("a"), .string("b")])
  }

  @Test func listOfMixedElementTypesThrows() {
    #expect(throws: CtyError("inconsistent list element types (string then number)")) {
      try CtyValue.list(of: .string, [.string("a"), .number(1)])
    }
  }

  @Test func listElementOfAnotherTypeThanTheElementTypeThrows() {
    #expect(throws: CtyError("inconsistent list element types (string then number)")) {
      try CtyValue.list(of: .string, [.number(1)])
    }
  }

  @Test func listTakesUnknownElements() throws {
    let list = try CtyValue.list(of: .string, [.unknown(.string), .dynamic])
    #expect(list.type == .list(.string))
    #expect(list.isKnown)
    #expect(list.isWhollyKnown == false)
    #expect(list.elementCount == 2)
  }

  @Test func emptyMapHasTheElementType() throws {
    let map = try CtyValue.map(of: .number, [:])
    #expect(map == .emptyMap(of: .number))
  }

  @Test func mapHasTheElementsUnderTheirKeys() throws {
    let map = try CtyValue.map(of: .number, ["a": .number(1), "b": .number(2)])
    #expect(map.type == .map(.number))
    #expect(map.dictionaryValue == ["a": .number(1), "b": .number(2)])
  }

  @Test func mapOfMixedElementTypesThrows() {
    #expect(throws: CtyError("inconsistent map element types (number then bool)")) {
      try CtyValue.map(of: .number, ["a": .number(1), "b": .true])
    }
  }

  @Test func mapTakesUnknownElements() throws {
    let map = try CtyValue.map(of: .number, ["a": .unknown(.number), "b": .dynamic])
    #expect(map.type == .map(.number))
    #expect(map.isKnown)
    #expect(map.isWhollyKnown == false)
    #expect(map.elementCount == 2)
  }

  @Test func emptySetHasTheElementType() throws {
    let set = try CtyValue.set(of: .bool, [])
    #expect(set == .emptySet(of: .bool))
  }

  @Test func setMakesEqualValuesOneElement() throws {
    let set = try CtyValue.set(of: .string, [.string("a"), .string("b"), .string("a")])
    #expect(set.type == .set(.string))
    #expect(set.arrayValue == [.string("a"), .string("b")])
  }

  @Test func setOfMixedElementTypesThrows() {
    #expect(throws: CtyError("inconsistent set element types (string then number)")) {
      try CtyValue.set(of: .string, [.string("a"), .number(1)])
    }
  }

  @Test func setTakesUnknownElements() throws {
    let set = try CtyValue.set(of: .string, [.string("a"), .unknown(.string), .dynamic])
    #expect(set.type == .set(.string))
    #expect(set.isKnown)
    #expect(set.isWhollyKnown == false)
  }

  @Test func listTakesTheElementTypeOfItsElements() throws {
    let list = try CtyValue.list([.dynamic, .string("a")])
    #expect(list.type == .list(.string))
    #expect(list.elementCount == 2)
  }

  @Test func listOfNoElementsThrows() {
    #expect(throws: CtyError("no element type for an empty list; use list(of:_:)")) {
      try CtyValue.list([])
    }
  }

  @Test func listOfElementsOfDifferentTypesThrows() {
    #expect(throws: CtyError("inconsistent list element types (string then number)")) {
      try CtyValue.list([.string("a"), .number(1)])
    }
  }

  @Test func mapTakesTheElementTypeOfItsElements() throws {
    let map = try CtyValue.map(["a": .number(1)])
    #expect(map.type == .map(.number))
  }

  @Test func mapOfNoElementsThrows() {
    #expect(throws: CtyError("no element type for an empty map; use map(of:_:)")) {
      try CtyValue.map([:])
    }
  }

  @Test func mapOfElementsOfDifferentTypesThrows() {
    // The order of the elements of a dictionary is not fixed, so the
    // message can name the types in either order.
    #expect(throws: CtyError.self) {
      try CtyValue.map(["a": .number(1), "b": .true])
    }
  }

  @Test func setTakesTheElementTypeOfItsElements() throws {
    let set = try CtyValue.set([.string("a")])
    #expect(set.type == .set(.string))
  }

  @Test func setOfNoElementsThrows() {
    #expect(throws: CtyError("no element type for an empty set; use set(of:_:)")) {
      try CtyValue.set([CtyValue]())
    }
  }

  @Test func setOfElementsOfDifferentTypesThrows() {
    #expect(throws: CtyError("inconsistent set element types (string then number)")) {
      try CtyValue.set([.string("a"), .number(1)])
    }
  }
}
