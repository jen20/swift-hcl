import Cty
import HCL
import Testing

private struct ApplyPathCase: Sendable, CustomTestStringConvertible {
  var start: CtyValue
  var path: CtyPath
  var want: CtyValue?
  var wantError: String

  init(_ start: CtyValue, _ path: CtyPath, _ want: CtyValue?, _ wantError: String) {
    self.start = start
    self.path = path
    self.want = want
    self.wantError = wantError
  }

  var id: String { "TestApplyPath/\(start.debugDescription) \(path.debugDescription)" }
  var testDescription: String { id }
}

private let root = CtyPath()
private let hello = CtyValue.string("hello")

private let applyPathCases: [ApplyPathCase] = try! [
  .init(hello, root, hello, ""),
  .init(
    hello, root.appendingIndex(.string("boop")), nil,
    "Invalid index: This value does not have any indices."),
  .init(
    hello, root.appendingIndex(.number(0)), nil,
    "Invalid index: This value does not have any indices."),
  .init(.list([hello]), root.appendingIndex(.number(0)), hello, ""),
  .init(.list([hello]).marked("x"), root.appendingIndex(.number(0)), hello.marked("x"), ""),
  .init(.tuple([hello]), root.appendingIndex(.number(0)), hello, ""),
  .init(
    CtyValue.map(["a": .string("foo").marked("x"), "b": .string("bar").marked("x")]).marked("x"),
    CtyPath.attribute("a"), CtyValue.string("foo").marked("x"), ""
  ),

  .init(
    .emptyList(of: .string), root.appendingIndex(.number(0)), nil,
    "Invalid index: The given key does not identify an element in this collection value: the collection has no elements."
  ),
  .init(
    .list([hello]), root.appendingIndex(.number(1)), nil,
    "Invalid index: The given key does not identify an element in this collection value: the given index is greater than or equal to the length of the collection."
  ),
  // The mark stops statements about the length of the list.
  .init(
    .list([hello]).marked("boop"), root.appendingIndex(.number(1)), nil,
    "Invalid index: The given key does not identify an element in this collection value."
  ),
  .init(
    .list([hello]), root.appendingIndex(.number(-1)), nil,
    "Invalid index: The given key does not identify an element in this collection value: a negative number is not a valid index for a sequence."
  ),
  .init(
    .list([hello]), root.appendingIndex(.number(0.5)), nil,
    "Invalid index: The given key does not identify an element in this collection value: indexing a sequence requires a whole number, but the given index has a fractional part."
  ),
  .init(
    .list([hello]), root.appendingIndex(.number(0)).appendingAttribute("foo"), nil,
    "Unsupported attribute: Can't access attributes on a primitive-typed value (string)."
  ),
  .init(
    .list([.emptyObject]), root.appendingIndex(.number(0)).appendingAttribute("foo"), nil,
    "Unsupported attribute: This object does not have an attribute named \"foo\"."
  ),
  .init(
    .list([.emptyObject]), root.appendingAttribute("foo"), nil,
    "Unsupported attribute: Can't access attributes on a list of objects. Did you mean to access an attribute for a specific element of the list, or across all elements of the list?"
  ),
  .init(
    .list([.object(["foo": .true])]), root.appendingAttribute("foo"), nil,
    "Unsupported attribute: Can't access attributes on a list of objects. Did you mean to access attribute \"foo\" for a specific element of the list, or across all elements of the list?"
  ),

  .init(
    .emptyTuple, root.appendingIndex(.number(0)), nil,
    "Invalid index: The given key does not identify an element in this collection value: the collection has no elements."
  ),
  .init(
    .tuple([hello]), root.appendingIndex(.number(1)), nil,
    "Invalid index: The given key does not identify an element in this collection value: the given index is greater than or equal to the length of the collection."
  ),
  .init(
    .tuple([hello]).marked("boop"), root.appendingIndex(.number(1)), nil,
    "Invalid index: The given key does not identify an element in this collection value."
  ),
  .init(
    .tuple([hello]), root.appendingIndex(.number(-1)), nil,
    "Invalid index: The given key does not identify an element in this collection value: a negative number is not a valid index for a sequence."
  ),
  .init(
    .tuple([hello]), root.appendingIndex(.number(0.5)), nil,
    "Invalid index: The given key does not identify an element in this collection value: indexing a sequence requires a whole number, but the given index has a fractional part."
  ),
  .init(
    .tuple([hello]), root.appendingIndex(.number(0)).appendingAttribute("foo"), nil,
    "Unsupported attribute: Can't access attributes on a primitive-typed value (string)."
  ),
  .init(
    .tuple([.emptyObject]), root.appendingIndex(.number(0)).appendingAttribute("foo"), nil,
    "Unsupported attribute: This object does not have an attribute named \"foo\"."
  ),
  .init(
    .tuple([.emptyObject]), root.appendingAttribute("foo"), nil,
    "Unsupported attribute: This value does not have any attributes."
  ),
  .init(
    .tuple([.object(["foo": .true])]), root.appendingAttribute("foo"), nil,
    "Unsupported attribute: This value does not have any attributes."
  ),

  .init(
    .set([hello]), root.appendingIndex(.number(1)), nil,
    "Invalid index: Elements of a set are identified only by their value and don't have any separate index or key to select with, so it's only possible to perform operations across all elements of the set."
  ),
  .init(
    .set([.emptyObject]), root.appendingAttribute("foo"), nil,
    "Unsupported attribute: Can't access attributes on a set of objects. Did you mean to access an attribute across all elements of the set?"
  ),
  .init(
    .null(.list(.string)), root.appendingIndex(.number(0)), nil,
    "Attempt to index null value: This value is null, so it does not have any indices."
  ),
  .init(
    .null(.map(.string)), root.appendingIndex(.number(0)), nil,
    "Attempt to index null value: This value is null, so it does not have any indices."
  ),
  .init(
    .null(.emptyObject), root.appendingAttribute("foo"), nil,
    "Attempt to get attribute from null value: This value is null, so it does not have any attributes."
  ),

  // Index and GetAttr keep marks, even when types and values are unknown,
  // as the cty GetAttr and Index methods do.
  .init(
    CtyValue.dynamic.marked("marked"), root.appendingAttribute("foo"),
    CtyValue.dynamic.marked("marked"), ""),
  .init(
    CtyValue.object(["foo": .string("should be marked")]).marked("marked"),
    root.appendingAttribute("foo"),
    CtyValue.string("should be marked").marked("marked"), ""
  ),
  .init(
    CtyValue.unknown(.object(["foo": .dynamic])).marked("marked"),
    root.appendingAttribute("foo"),
    CtyValue.dynamic.marked("marked"), ""
  ),
  .init(
    CtyValue.dynamic.marked("marked"), root.appendingIndex(.string("foo")),
    CtyValue.dynamic.marked("marked"), ""
  ),
  .init(
    CtyValue.object(["foo": .string("should be marked")]).marked("marked"),
    root.appendingIndex(.string("foo")), CtyValue.string("should be marked").marked("marked"), ""
  ),
  .init(
    CtyValue.unknown(.object(["foo": .dynamic])).marked("marked"),
    root.appendingIndex(.string("foo")), CtyValue.dynamic.marked("marked"), ""
  ),
  .init(
    CtyValue.dynamic.marked("marked"), root.appendingIndex(.number(0)),
    CtyValue.dynamic.marked("marked"), ""
  ),
  .init(
    CtyValue.list([.string("should be marked")]).marked("marked"), root.appendingIndex(.number(0)),
    CtyValue.string("should be marked").marked("marked"), ""
  ),
  .init(
    CtyValue.unknown(.list(.string)).marked("marked"), root.appendingIndex(.number(0)),
    CtyValue.unknown(.string).marked("marked"), ""
  ),

  .init(
    CtyValue.dynamic.marked("marked"), root.appendingIndex(.unknown(.string)),
    CtyValue.dynamic.marked("marked"), ""
  ),
  .init(
    CtyValue.object(["foo": .string("should be marked")]).marked("marked"),
    root.appendingIndex(.unknown(.string)), CtyValue.dynamic.marked("marked"), ""
  ),
  .init(
    CtyValue.unknown(.object(["foo": .dynamic])).marked("marked"),
    root.appendingIndex(.unknown(.string)), CtyValue.dynamic.marked("marked"), ""
  ),
  .init(
    CtyValue.dynamic.marked("marked"), root.appendingIndex(.unknown(.number)),
    CtyValue.dynamic.marked("marked"), ""
  ),
  .init(
    CtyValue.list([.string("should be marked")]).marked("marked"),
    root.appendingIndex(.unknown(.number)),
    CtyValue.unknown(.string).marked("marked"), ""
  ),
  .init(
    CtyValue.unknown(.list(.string)).marked("marked"), root.appendingIndex(.unknown(.number)),
    CtyValue.unknown(.string).marked("marked"), ""
  ),
]

private struct IndexCase: Sendable, CustomTestStringConvertible {
  var name: String
  var collection: CtyValue
  var key: CtyValue
  var want: CtyValue
  var error: String = ""

  var testDescription: String { name }
}

private let indexCases: [IndexCase] = try! [
  .init(
    name: "marked key to maked value", collection: .list([.string("a")]),
    key: CtyValue.number(0).marked("marked"), want: CtyValue.string("a").marked("marked")),
  .init(
    name: "missing list key", collection: .list([.string("a")]),
    key: CtyValue.number(1).marked("marked"), want: .dynamic, error: "Invalid index"),
  .init(
    name: "null marked key", collection: .list([.string("a")]),
    key: CtyValue.null(.number).marked("marked"), want: .dynamic, error: "Invalid index"),
  .init(name: "dynamic key", collection: .list([.string("a")]), key: .dynamic, want: .dynamic),
  .init(
    name: "invalid marked key type", collection: .list([.string("a")]),
    key: CtyValue.string("foo").marked("marked"), want: .dynamic, error: "Invalid index"),
  .init(
    name: "marked map key", collection: .map(["foo": .string("a")]),
    key: CtyValue.string("foo").marked("marked"), want: CtyValue.string("a").marked("marked")),
  .init(
    name: "missing marked map key", collection: .map(["foo": .string("a")]),
    key: CtyValue.string("bar").marked("mark"), want: .dynamic, error: "Invalid index"),
  // An object attribute is fetched by a string index, and the marks of
  // the key are not kept.
  .init(
    name: "marked object key", collection: .object(["foo": .string("a")]),
    key: CtyValue.string("foo").marked("marked"), want: .string("a")),
  .init(
    name: "invalid marked object key type", collection: .object(["foo": .string("a")]),
    key: CtyValue.list([.null(.string)]).marked("marked"), want: .dynamic, error: "Invalid index"),
  .init(
    name: "invalid marked object key", collection: .object(["foo": .string("a")]),
    key: CtyValue.number(0).marked("marked"), want: .dynamic, error: "Invalid index"),
  .init(
    name: "unknown object", collection: .unknown(.object(["foo": .string])),
    key: .string("foo"), want: .unknown(.string)),
  .init(
    name: "unknown object, invalid index", collection: .unknown(.object(["foo": .string])),
    key: .number(0), want: .dynamic, error: "Invalid index"),
]

@Suite struct OpsTests {
  @Test("TestApplyPath", arguments: applyPathCases)
  fileprivate func applyPath(_ test: ApplyPathCase) throws {
    let (got, diagnostics) = test.path.apply(to: test.start, range: nil).pair
    if !test.wantError.isEmpty {
      #expect(diagnostics.hasErrors)
      try #require(diagnostics.count == 1)
      #expect(diagnostics[0].summary + ": " + diagnostics[0].detail == test.wantError)
      return
    }
    #expect(!diagnostics.hasErrors, "\(diagnostics)")
    #expect(got == test.want)
  }

  @Test("TestIndex", arguments: indexCases)
  fileprivate func index(_ test: IndexCase) throws {
    let (got, diagnostics) = test.collection.element(at: test.key, range: nil).pair
    if !test.error.isEmpty {
      #expect(diagnostics.hasErrors)
      try #require(diagnostics.count == 1)
      #expect(diagnostics[0].summary == test.error)
      return
    }
    #expect(!diagnostics.hasErrors, "\(diagnostics)")
    #expect(got == test.want)
  }

  // The details of keys that do not convert. The texts are
  // those of go-cty.
  @Test func keyConversionErrors() throws {
    let prefix = "The given key does not identify an element in this collection value: "
    let (_, list) = try CtyValue.list([.string("a")]).element(at: .string("foo"), range: nil).pair
    #expect(list.first?.detail == prefix + "a number is required.")
    let (_, object) = try CtyValue.object(["a": .true]).element(
      at: .list([.string("a")]), range: nil
    )
    .pair
    #expect(object.first?.detail == prefix + "string required, but have list of string.")
    let (value, _) = try CtyValue.list([.string("a"), .string("b")]).element(
      at: .string("1"), range: nil
    )
    .pair
    #expect(value == .string("b"))
  }
}
