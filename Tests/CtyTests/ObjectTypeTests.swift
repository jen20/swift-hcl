import Cty
import Testing

@Suite struct ObjectTypeTests {
  static let equalsCases: [(CtyType, CtyType, Bool)] = [
    (.object([:]), .object([:]), true),
    (.object(["name": .string]), .object(["name": .string]), true),
    // Attribute names should be normalized
    (
      .object(["h\u{00e9}llo": .string]),  // precombined é
      .object(["he\u{0301}llo": .string]),  // e with combining acute accent
      true
    ),
    (
      .object(["person": .object(["name": .string])]),
      .object(["person": .object(["name": .string])]),
      true
    ),
    (.object(["name": .string]), .object([:]), false),
    (.object(["name": .string]), .object(["name": .number]), false),
    (.object(["name": .string]), .object(["nombre": .string]), false),
    (.object(["name": .string]), .object(["name": .string, "age": .number]), false),
    (
      .object(["person": .object(["name": .string])]),
      .object(["person": .object(["name": .string, "age": .number])]),
      false
    ),
    (
      .object(["person": .bool], optional: ["person"]),
      .object(["person": .bool], optional: ["person"]),
      true
    ),
    (
      .object(["person": .object(["name": .string])]),
      .object(["person": .bool], optional: ["person"]),
      false
    ),
    (
      .object(["person": .bool], optional: ["person"]),
      .object(["person": .object(["name": .string])]),
      false
    ),
  ]

  @Test("TestObjectTypeEquals", arguments: equalsCases)
  func objectTypeEquals(lhs: CtyType, rhs: CtyType, expected: Bool) {
    #expect((lhs == rhs) == expected)
  }
}
