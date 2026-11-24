import Cty
import TestSupport
import Testing

@Suite struct TypeTests {
  static let hasDynamicTypesCases: [(CtyType, Bool)] = [
    (.dynamic, true),
    (.list(.dynamic), true),
    (.tuple([.string, .dynamic]), true),
    (.object(["a": .string, "unknown": .dynamic]), true),
    (.list(.object(["a": .string, "unknown": .dynamic])), true),
    (.tuple([.object(["a": .string, "unknown": .dynamic])]), true),
  ]

  @Test("TestHasDynamicTypes", arguments: hasDynamicTypesCases)
  func hasDynamicTypes(type: CtyType, expected: Bool) {
    #expect(type.hasDynamicTypes == expected)
  }

  static let withoutOptionalAttributesDeepCases: [(CtyType, CtyType)] = [
    (.dynamic, .dynamic),
    (.list(.dynamic), .list(.dynamic)),
    (.tuple([.string, .dynamic]), .tuple([.string, .dynamic])),
    (
      .object(["a": .string, "unknown": .dynamic]),
      .object(["a": .string, "unknown": .dynamic])
    ),
    (
      .object(["a": .string, "unknown": .dynamic], optional: ["a"]),
      .object(["a": .string, "unknown": .dynamic])
    ),
    (
      .map(.object(["a": .string, "unknown": .dynamic], optional: ["a"])),
      .map(.object(["a": .string, "unknown": .dynamic]))
    ),
    (
      .set(.object(["a": .string, "unknown": .dynamic], optional: ["a"])),
      .set(.object(["a": .string, "unknown": .dynamic]))
    ),
    (
      .list(.object(["a": .string, "unknown": .dynamic], optional: ["a"])),
      .list(.object(["a": .string, "unknown": .dynamic]))
    ),
    (
      .tuple([
        .object(["a": .string, "unknown": .dynamic], optional: ["a"]),
        .object(["b": .number], optional: ["b"]),
      ]),
      .tuple([
        .object(["a": .string, "unknown": .dynamic]),
        .object(["b": .number]),
      ])
    ),
  ]

  @Test("TestWithoutOptionalAttributesDeep", arguments: withoutOptionalAttributesDeepCases)
  func withoutOptionalAttributes(type: CtyType, expected: CtyType) {
    #expect(type.withoutOptionalAttributes() == expected)
  }

  // An absent type is nil.
  @Test("TestNilTypeEquals")
  func nilTypeEquals() {
    let type: CtyType? = nil
    #expect(type == nil)
  }

  static let debugStringCases: [(CtyType, String)] = [
    (.dynamic, "cty.DynamicPseudoType"),
    (.string, "cty.String"),
    (.tuple([.string, .bool]), "cty.Tuple([]cty.Type{cty.String, cty.Bool})"),
    (.number, "cty.Number"),
    (.bool, "cty.Bool"),
    (.list(.string), "cty.List(cty.String)"),
    (.list(.list(.string)), "cty.List(cty.List(cty.String))"),
    (.list(.bool), "cty.List(cty.Bool)"),
    (.set(.string), "cty.Set(cty.String)"),
    (.set(.map(.string)), "cty.Set(cty.Map(cty.String))"),
    (.set(.bool), "cty.Set(cty.Bool)"),
    (.tuple([.bool]), "cty.Tuple([]cty.Type{cty.Bool})"),
    (.map(.string), "cty.Map(cty.String)"),
    (.map(.set(.string)), "cty.Map(cty.Set(cty.String))"),
    (.map(.bool), "cty.Map(cty.Bool)"),
    (.object(["foo": .bool]), #"cty.Object(map[string]cty.Type{"foo":cty.Bool})"#),
    (
      .object(["foo": .bool, "bar": .string], optional: ["bar"]),
      #"cty.ObjectWithOptionalAttrs(map[string]cty.Type{"bar":cty.String, "foo":cty.Bool}, []string{"bar"})"#
    ),
  ]

  @Test("TestTypeDebugString", arguments: debugStringCases)
  func typeDebugString(type: CtyType, want: String) {
    #expect(goText(type) == want)
  }

  // The friendly names.
  @Test(arguments: [
    (CtyType.string, "string", "string"),
    (.number, "number", "number"),
    (.bool, "bool", "bool"),
    (.dynamic, "dynamic", "any type"),
    (.list(.string), "list of string", "list of string"),
    (.map(.list(.number)), "map of list of number", "map of list of number"),
    (.set(.dynamic), "set of dynamic", "set of any single type"),
    (.list(.map(.dynamic)), "list of map of dynamic", "list of map of any single type"),
    (.object(["a": .string]), "object", "object"),
    (.emptyTuple, "tuple", "tuple"),
    (.list(.emptyObject), "list of object", "list of object"),
  ])
  func friendlyNames(type: CtyType, name: String, constraintName: String) {
    #expect(type.friendlyName == name)
    #expect(type.friendlyNameForConstraint == constraintName)
  }

  @Test func equality() {
    #expect(CtyType.string == .string)
    #expect(CtyType.string != .number)
    #expect(CtyType.bool != .dynamic)
    #expect(CtyType.dynamic == .dynamic)
    #expect(CtyType.list(.string) == .list(.string))
    #expect(CtyType.list(.string) != .set(.string))
    #expect(CtyType.map(.string) != .map(.number))
    #expect(CtyType.set(.string) != .list(.string))
  }

  // Equal types have equal hashes.
  @Test func hashing() {
    let types: Set<CtyType> = [
      .list(.string), .list(.string), .map(.string), .object(["a": .string]),
      .object(["a": .string]), .object(["a": .string], optional: ["a"]), .tuple([.bool]),
      .tuple([.bool]),
    ]
    #expect(types.count == 5)
  }

  // The accessors of the collection types.
  @Test func collectionTypes() {
    #expect(CtyType.list(.string).isListType)
    #expect(CtyType.list(.string).listElementType == .string)
    #expect(CtyType.map(.string).listElementType == nil)
    #expect(CtyType.map(.bool).isMapType)
    #expect(CtyType.map(.bool).mapElementType == .bool)
    #expect(CtyType.set(.number).isSetType)
    #expect(CtyType.set(.number).setElementType == .number)
    for type in [CtyType.list(.string), .map(.string), .set(.string)] {
      #expect(type.isCollectionType)
      #expect(type.elementType == .string)
    }
    for type in [CtyType.string, .emptyObject, .emptyTuple, .dynamic] {
      #expect(!type.isCollectionType)
    }
  }

  // The accessors of the structural types.
  @Test func structuralTypes() {
    let object = CtyType.object(["name": .string, "age": .number], optional: ["age"])
    #expect(object.isObjectType)
    #expect(object.hasAttribute("name"))
    #expect(!object.hasAttribute("nombre"))
    #expect(object.attributeType("age") == .number)
    #expect(object.attributeTypes == ["name": .string, "age": .number])
    #expect(object.optionalAttributes == ["age"])
    #expect(object.isAttributeOptional("age"))
    #expect(!object.isAttributeOptional("name"))
    // Attribute names are normalized.
    #expect(CtyType.object(["he\u{0301}llo": .string]).hasAttribute("h\u{00e9}llo"))

    let tuple = CtyType.tuple([.string, .bool])
    #expect(tuple.isTupleType)
    #expect(tuple.length == 2)
    #expect(tuple.tupleElementType(at: 1) == .bool)
    #expect(tuple.tupleElementTypes == [.string, .bool])
    #expect(CtyType.emptyTuple == .tuple([]))
    #expect(CtyType.emptyObject == .object([:]))
    #expect(goText(CtyType.emptyObject) == "cty.EmptyObject")
    #expect(goText(CtyType.emptyTuple) == "cty.EmptyTuple")
  }

  // Types nested deeper than a recursive walk can handle.
  @Test func deeplyNestedTypes() {
    let depth = 100_000
    var a = CtyType.string
    var b = CtyType.string
    for i in 0..<depth {
      a = i % 2 == 0 ? .list(a) : .tuple([a])
      b = i % 2 == 0 ? .list(b) : .tuple([b])
    }
    #expect(a == b)
    #expect(a.hashValue == b.hashValue)
    #expect(!a.hasDynamicTypes)
    #expect(a.withoutOptionalAttributes() == a)
    #expect(a.friendlyName == "tuple")
    #expect(a.debugDescription.count > depth)
    #expect(a.conformanceErrors(to: b).isEmpty)
  }
}
