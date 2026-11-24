import Cty
import TestSupport
import Testing

/// A rule that the table of cases can hold.
private typealias TestRule =
  @Sendable (CtyMark, CtyPath) -> (
    action: CtyValue.MarkAction?, error: (any Error)?
  )

/// A function that is inert, and makes an error if it is called.
private let unobserved: TestRule = { _, _ in
  (nil, CtyError("this error should not be observed"))
}

/// A function that does the action for the mark, and nothing for others.
private func on(_ wanted: String, _ action: CtyValue.MarkAction) -> TestRule {
  { mark, _ in (mark == CtyMark(wanted) ? action : nil, nil) }
}

/// A function that makes an error for the mark, with the action.
private func error(on wanted: String, _ action: CtyValue.MarkAction?) -> TestRule {
  { mark, path in
    guard mark == CtyMark(wanted) else { return (nil, nil) }
    return (action, CtyError("found mark \"\(wanted)\" at path \(goText(path))"))
  }
}

private let nullDynamic = CtyValue.null(.dynamic)

@Suite struct MarksRewriteTests {
  fileprivate static let cases: [(String, CtyValue, [TestRule], CtyValue, String?)] = try! [
    ("null with no marks nor funcs", nullDynamic, [], nullDynamic, nil),
    ("null with no marks and unused func", nullDynamic, [unobserved], nullDynamic, nil),
    (
      "null with mark but no funcs", nullDynamic.marked("irrelevant"), [],
      nullDynamic.marked("irrelevant"), nil
    ),
    (
      "null with mark that is unaffected by func", nullDynamic.marked("irrelevant"),
      [
        { mark, path in
          if mark != CtyMark("irrelevant") || !path.isEmpty {
            return (nil, CtyError("this error should not be observed"))
          }
          return (nil, nil)
        }
      ],
      nullDynamic.marked("irrelevant"), nil
    ),
    (
      "null with mark and func that's blocked by earlier func", nullDynamic.marked("maybe bad"),
      [{ _, _ in (.keep, nil) }, unobserved],
      nullDynamic.marked("maybe bad"), nil
    ),
    (
      "null with mark and func that's not blocked by earlier func",
      nullDynamic.marked("maybe bad"),
      [{ _, _ in (nil, nil) }, error(on: "maybe bad", .drop)],
      nullDynamic, #"found mark "maybe bad" at path cty.Path(nil)"#
    ),
    (
      "null with marks, one of which is dropped", nullDynamic.marked("keep").marked("drop"),
      [on("drop", .drop)],
      nullDynamic.marked("keep"), nil
    ),
    (
      "null with marks, one of which is replaced", nullDynamic.marked("keep").marked("drop"),
      [on("drop", .replace(CtyMark("replacement")))],
      nullDynamic.marked("keep").marked("replacement"), nil
    ),
    (
      "null with a mark that causes an error", nullDynamic.marked("bad").marked("irrelevant"),
      [error(on: "bad", .drop)],
      nullDynamic.marked("irrelevant"), #"found mark "bad" at path cty.Path(nil)"#
    ),

    // A set cannot hold individually marked elements, so this function
    // treats a set as a primitive value.
    (
      "set with marks, one of which is dropped",
      CtyValue.set([.true]).marked("drop").marked("keep"),
      [on("drop", .drop)],
      CtyValue.set([.true]).marked("keep"), nil
    ),

    (
      "list with no marks and inert wrangle func",
      .list([.string("unmarked 1"), .string("unmarked 2"), .string("unmarked 3")]),
      [unobserved],
      .list([.string("unmarked 1"), .string("unmarked 2"), .string("unmarked 3")]), nil
    ),
    (
      "list with nested marks, one of which is dropped",
      .list([
        .string("unmarked"),
        CtyValue.string("marked 1").marked("drop"),
        CtyValue.string("marked 2").marked("drop").marked("keep"),
        CtyValue.string("marked 3").marked("keep"),
      ]),
      [on("drop", .drop)],
      .list([
        .string("unmarked"),
        .string("marked 1"),
        CtyValue.string("marked 2").marked("keep"),
        CtyValue.string("marked 3").marked("keep"),
      ]), nil
    ),
    (
      "tuple with nested marks, one of which is dropped",
      .tuple([
        .true,
        CtyValue.string("marked 1").marked("drop"),
        CtyValue.string("marked 2").marked("drop").marked("keep"),
        CtyValue.string("marked 3").marked("keep"),
      ]),
      [on("drop", .drop)],
      .tuple([
        .true,
        .string("marked 1"),
        CtyValue.string("marked 2").marked("keep"),
        CtyValue.string("marked 3").marked("keep"),
      ]), nil
    ),
    (
      "list with nested marks, one of which is expanded",
      .list([
        .string("unmarked"),
        CtyValue.string("marked 1").marked("expand"),
        CtyValue.string("marked 2").marked("expand").marked("keep"),
        CtyValue.string("marked 3").marked("keep"),
      ]),
      [on("expand", .expand)],
      CtyValue.list([
        .string("unmarked"),
        CtyValue.string("marked 1").marked("expand"),
        CtyValue.string("marked 2").marked("expand").marked("keep"),
        CtyValue.string("marked 3").marked("keep"),
      ]).marked("expand"), nil
    ),
    (
      "list with nested mark that causes error",
      .list([
        .string("unmarked 1"), CtyValue.string("marked").marked("bad"), .string("unmarked 2"),
      ]),
      [error(on: "bad", nil)],
      .list([
        .string("unmarked 1"), CtyValue.string("marked").marked("bad"), .string("unmarked 2"),
      ]),
      #"found mark "bad" at path cty.Path{cty.IndexStep{Key:cty.NumberIntVal(1)}}"#
    ),
    (
      "list with nested marks that cause error",
      .list([
        .string("unmarked 1"),
        CtyValue.string("marked 1").marked("bad"),
        CtyValue.string("marked 2").marked("bad"),
        .string("unmarked 2"),
      ]),
      [error(on: "bad", nil)],
      .list([
        .string("unmarked 1"),
        CtyValue.string("marked 1").marked("bad"),
        CtyValue.string("marked 2").marked("bad"),
        .string("unmarked 2"),
      ]),
      #"""
      found mark "bad" at path cty.Path{cty.IndexStep{Key:cty.NumberIntVal(1)}}
      found mark "bad" at path cty.Path{cty.IndexStep{Key:cty.NumberIntVal(2)}}
      """#
    ),

    (
      "object with no marks and inert wrangle func",
      .object([
        "name": .string("Bob"),
        "age": .number(84),
        "friends": .list([.string("Harpreet"), .string("Amanda")]),
      ]),
      [unobserved],
      .object([
        "name": .string("Bob"),
        "age": .number(84),
        "friends": .list([.string("Harpreet"), .string("Amanda")]),
      ]), nil
    ),
    (
      "object with marks, one of which is dropped",
      .object([
        "name": .string("Bob"),
        "age": CtyValue.number(84).marked("drop").marked("keep"),
        "friends": .list([
          CtyValue.string("Harpreet").marked("drop"), CtyValue.string("Amanda").marked("keep"),
        ]),
      ]),
      [on("drop", .drop)],
      .object([
        "name": .string("Bob"),
        "age": CtyValue.number(84).marked("keep"),
        "friends": .list([.string("Harpreet"), CtyValue.string("Amanda").marked("keep")]),
      ]), nil
    ),
    (
      "object with marks, one of which is expanded",
      CtyValue.object([
        "name": .string("Bob"),
        "age": CtyValue.number(84).marked("keep"),
        "friends": .list([
          CtyValue.string("Harpreet").marked("expand"), CtyValue.string("Amanda").marked("keep"),
        ]),
      ]).marked("keep"),
      [on("expand", .expand)],
      CtyValue.object([
        "name": .string("Bob"),
        "age": CtyValue.number(84).marked("keep"),
        "friends": .list([
          CtyValue.string("Harpreet").marked("expand"), CtyValue.string("Amanda").marked("keep"),
        ]),
      ]).marked("keep").marked("expand"), nil
    ),
    (
      "map with no marks and inert wrangle func",
      .map(["foo": .string("bar"), "baz": .string("beep")]),
      [unobserved],
      .map(["foo": .string("bar"), "baz": .string("beep")]), nil
    ),
    (
      "map with marks, one of which is dropped",
      .map([
        "unmarked 1": .string("unmarked"),
        "marked 1": CtyValue.string("marked").marked("keep"),
        "marked 2": CtyValue.string("marked").marked("keep").marked("drop"),
        "marked 3": CtyValue.string("marked").marked("drop"),
        "unmarked 2": .string("unmarked"),
      ]),
      [on("drop", .drop)],
      .map([
        "unmarked 1": .string("unmarked"),
        "marked 1": CtyValue.string("marked").marked("keep"),
        "marked 2": CtyValue.string("marked").marked("keep"),
        "marked 3": .string("marked"),
        "unmarked 2": .string("unmarked"),
      ]), nil
    ),
  ]

  @Test("TestValueWrangleMarksDeep", arguments: cases)
  fileprivate func wrangleMarksDeep(
    name: String, input: CtyValue, funcs: [TestRule], want: CtyValue, wantError: String?
  ) {
    let (got, errors) = input.rewritingMarks(funcs.map { f in { f($0, $1) } })
    // The expected text has a newline between the errors, as in go-cty.
    let gotError = errors.isEmpty ? nil : errors.map(errorText).joined(separator: "\n")
    #expect(gotError == wantError)
    #expect(got == want)
  }

  // An error at a path that is not empty is a path error.
  @Test func errorsAtPathsArePathErrors() throws {
    let input = try CtyValue.list([.string("a"), CtyValue.string("b").marked("bad")])
    let (_, errors) = input.rewritingMarks(error(on: "bad", nil))
    let pathError = try? #require(errors.first as? CtyPathError)
    #expect(pathError?.path == .index(1))
  }
}
