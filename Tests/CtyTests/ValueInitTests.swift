import Cty
import Testing

@Suite struct ValueInitTests {
  @Test("TestSetVal")
  func setVal() throws {
    let plain = try CtyValue.set([.true])
    let marked = try CtyValue.set([.true]).marked(1)
    let deepMarked = try CtyValue.set([CtyValue.true.marked(2), CtyValue.true.marked(3)])

    #expect(plain != marked)
    #expect(marked != deepMarked)
    #expect(marked.marks == CtyValueMarks(1))
    // Both marks 2 and 3 stay, though both mark the value True, and so
    // the set has one element.
    #expect(deepMarked.marks == CtyValueMarks(2, 3))
    #expect(try deepMarked.unmarked().value == .set([.true]))
  }

  static let nestedStructuresCases: [(String, [CtyValue])] = try! [
    ("set", [.set([.number(5)])]),
    ("doubly nested set", [.set([.set([.number(5)])])]),
    ("list", [.list([.number(5)])]),
    ("doubly nested list", [.list([.list([.number(5)])])]),
    ("map", [.map(["key": .number(5)])]),
    ("doubly nested map", [.map(["key": .map(["child": .string("hello world")])])]),
    ("tuple", [.tuple([.number(5)])]),
    ("doubly nested tuple", [.tuple([.tuple([.number(5)])])]),
  ]

  @Test("TestSetVal_nestedStructures", arguments: nestedStructuresCases.enumerated().map { $0 })
  func setValNestedStructures(index: Int, test: (name: String, elements: [CtyValue])) throws {
    let set = try CtyValue.set(test.elements)
    #expect(set.type == .set(test.elements[0].type))
  }

  static let canListCases: [([CtyValue], Bool)] = try! [
    // Valid lists
    ([.string("Hello"), .string("World")], true),
    ([.number(13), .number(31)], true),
    ([.bool(true), .bool(false)], true),
    (
      [
        .list([.string("Hello"), .string("World")]),
        .list([.string("beep"), .string("boop"), .string("bloop")]),
      ], true
    ),
    ([.map(["a": .string("Hello")]), .map(["c": .string("World")])], true),
    (
      [
        .set([.string("Hello"), .string("World")]),
        .set([.string("beep"), .string("boop"), .string("bloop")]),
      ], true
    ),
    // invalid list elements
    ([.string("hello"), .number(13)], false),
    ([.list([.string("Hello"), .string("World")]), .map(["a": .string("bloop")])], false),
    (  // List of string and List of lists
      [
        .list([.string("Hello"), .string("World")]),
        .list([.list([.string("a"), .string("b")]), .list([.string("c"), .string("d")])]),
      ], false
    ),
    (  // Inconsistent map elements
      [.map(["a": .string("Hello")]), .map(["a": .bool(true)])], false
    ),
  ]

  // The cases have no names, so the IDs use the index.
  @Test("TestCanListVal", arguments: canListCases.enumerated().map { $0 })
  func canListVal(index: Int, test: (elements: [CtyValue], want: Bool)) {
    #expect(((try? CtyValue.list(test.elements)) != nil) == test.want)
  }

  static let canSetCases: [([CtyValue], Bool)] = try! [
    // Valid set elements
    ([.string("Hello"), .string("World")], true),
    ([CtyValue.string("Hello").marked(1), CtyValue.string("World").marked(2)], true),
    ([.number(13), .number(31)], true),
    ([.bool(true), .bool(false)], true),
    (
      [
        .list([.string("Hello"), .string("World")]),
        .list([.string("beep"), .string("boop"), .string("bloop")]),
      ], true
    ),
    ([.map(["a": .string("Hello")]), .map(["c": .string("World")])], true),
    (
      [
        .set([.string("Hello"), .string("World")]),
        .set([.string("beep"), .string("boop"), .string("bloop")]),
      ], true
    ),
    // invalid set elements
    ([.string("hello"), .number(13)], false),
    ([.list([.string("Hello"), .string("World")]), .map(["a": .string("bloop")])], false),
    (  // List of string and List of lists
      [
        .list([.string("Hello"), .string("World")]),
        .list([.list([.string("a"), .string("b")]), .list([.string("c"), .string("d")])]),
      ], false
    ),
    (  // Inconsistent map elements
      [.map(["a": .string("Hello")]), .map(["a": .bool(true)])], false
    ),
  ]

  // The cases have no names, so the IDs use the index.
  @Test("TestCanSetVal", arguments: canSetCases.enumerated().map { $0 })
  func canSetVal(index: Int, test: (elements: [CtyValue], want: Bool)) {
    #expect(((try? CtyValue.set(test.elements)) != nil) == test.want)
  }

  static let canMapCases: [([String: CtyValue], Bool)] = try! [
    // Valid maps
    (["a": .string("Hello"), "b": .string("World")], true),
    (["one": .number(13), "two": .number(31)], true),
    (["one": .bool(true), "two": .bool(false)], true),
    (
      [
        "lista": .list([.string("Hello"), .string("World")]),
        "listb": .list([.string("beep"), .string("boop"), .string("bloop")]),
      ], true
    ),
    (
      ["map_a": .map(["a": .string("Hello")]), "map_b": .map(["c": .string("World")])], true
    ),
    (
      [
        "set_a": .set([.string("Hello"), .string("World")]),
        "set_b": .set([.string("beep"), .string("boop"), .string("bloop")]),
      ], true
    ),
    // invalid map elements
    (["one": .string("hello"), "two": .number(13)], false),
    (
      ["one": .list([.string("Hello"), .string("World")]), "two": .map(["a": .string("bloop")])],
      false
    ),
    (
      [
        "one": .list([.string("Hello"), .string("World")]),
        "two": .list([.list([.string("a"), .string("b")]), .list([.string("c"), .string("d")])]),
      ], false
    ),
    (  // Inconsistent map elements
      ["one": .map(["a": .string("Hello")]), "two": .map(["a": .bool(true)])], false
    ),
  ]

  // The cases have no names, so the IDs use the index.
  @Test("TestCanMapVal", arguments: canMapCases.enumerated().map { $0 })
  func canMapVal(index: Int, test: (elements: [String: CtyValue], want: Bool)) {
    #expect(((try? CtyValue.map(test.elements)) != nil) == test.want)
  }

  /// A map with elements of different types gives an error that names the
  /// first two types that differ in the order of the keys, whatever the
  /// order of the dictionary.
  @Test func mapErrorFollowsKeyOrder() {
    var elements: [String: CtyValue] = ["a": .string("s"), "b": .number(1)]
    for (index, key) in "cdefghijklmnopqrstuvwxyz".enumerated() {
      elements[String(key)] = index.isMultiple(of: 2) ? .true : .emptyList(of: .string)
    }
    let string = CtyType.string.description
    let number = CtyType.number.description
    #expect(throws: CtyError("inconsistent map element types (\(string) then \(number))")) {
      try CtyValue.map(elements)
    }
    #expect(throws: CtyError("inconsistent map element types (\(string) then \(number))")) {
      try CtyValue.map(of: .string, elements)
    }
  }
}
