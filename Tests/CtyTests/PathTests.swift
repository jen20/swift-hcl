import Cty
import Testing

@Suite struct PathTests {
  static let applyCases: [(start: CtyValue, path: CtyPath, want: CtyValue?, wantError: String?)] =
    try! [
      (.string("hello"), [], .string("hello"), nil),
      (
        .string("hello"), CtyPath().appendingIndex(.string("boop")), nil,
        "at step 0: not a map type"
      ),
      (.string("hello"), CtyPath().appendingIndex(.number(0)), nil, "at step 0: not a list type"),
      (.list([.string("hello")]), CtyPath().appendingIndex(.number(0)), .string("hello"), nil),
      (.tuple([.string("hello")]), CtyPath().appendingIndex(.number(0)), .string("hello"), nil),
      (
        .emptyList(of: .string), CtyPath().appendingIndex(.number(0)), nil,
        "at step 0: value does not have given index key"
      ),
      (
        .list([.string("hello")]), CtyPath().appendingIndex(.number(1)), nil,
        "at step 0: value does not have given index key"
      ),
      (
        .list([.string("hello")]), CtyPath().appendingIndex(.number(0)).appendingAttribute("foo"),
        nil,
        "at step 1: not an object type"
      ),
      (
        .list([.emptyObject]), CtyPath().appendingIndex(.number(0)).appendingAttribute("foo"), nil,
        #"at step 1: object has no attribute "foo""#
      ),
      (
        .null(.list(.string)), CtyPath().appendingIndex(.number(0)), nil,
        "at step 0: cannot index a null value"
      ),
      (
        .null(.map(.string)), CtyPath().appendingIndex(.number(0)), nil,
        "at step 0: cannot index a null value"
      ),
      (
        .null(.emptyObject), CtyPath().appendingAttribute("foo"), nil,
        "at step 0: cannot access attributes on a null value"
      ),
      (
        CtyValue.list([CtyValue.list([.string("hello")]).marked(2)]).marked(1),
        CtyPath().appendingIndex(.number(0)).appendingIndex(.number(0)),
        CtyValue.string("hello").marked(1).marked(2),
        nil
      ),
      (
        CtyValue.tuple([CtyValue.list([.string("hello")]).marked(2)]).marked(1),
        CtyPath().appendingIndex(.number(0)).appendingIndex(.number(0)),
        CtyValue.string("hello").marked(1).marked(2),
        nil
      ),
      (
        CtyValue.map(["hello": .string("there")]).marked(1),
        CtyPath().appendingIndex(.string("hello")),
        CtyValue.string("there").marked(1), nil
      ),
      (
        CtyValue.object(["hello": .string("there")]).marked(1), .attribute("hello"),
        CtyValue.string("there").marked(1), nil
      ),
      (
        .list([CtyValue.string("hello").marked(1)]), CtyPath().appendingIndex(.number(0)),
        CtyValue.string("hello").marked(1), nil
      ),
      (
        .tuple([CtyValue.string("hello").marked(1)]), CtyPath().appendingIndex(.number(0)),
        CtyValue.string("hello").marked(1), nil
      ),
      (
        .map(["hello": CtyValue.string("there").marked(1)]),
        CtyPath().appendingIndex(.string("hello")),
        CtyValue.string("there").marked(1), nil
      ),
      (
        .object(["hello": CtyValue.string("there").marked(1)]), .attribute("hello"),
        CtyValue.string("there").marked(1), nil
      ),
      // The mark of an element moves to the set as a whole.
      (
        CtyValue.set([CtyValue.string("hello").marked(1)]).marked(2), .index(.string("hello")),
        CtyValue.string("hello").marked(1).marked(2), nil
      ),
      (
        CtyValue.set([CtyValue.string("hello").marked(1)]).marked(2),
        .index(.string("not present")),
        nil, "at step 0: set does not contain the requested element"
      ),
      (
        CtyValue.set([CtyValue.string("hello").marked(1), .unknown(.string)]).marked(2),
        .index(.string("not present")), CtyValue.unknown(.string).marked(1).marked(2), nil
      ),
      // A key of the wrong type is the same as a key that is not present, as
      // in Value.HasElement.
      (
        CtyValue.set([CtyValue.string("hello").marked(1)]).marked(2), .index(.true), nil,
        "at step 0: set does not contain the requested element"
      ),
      // Null is a valid element of a set, but this set does not have it.
      (
        CtyValue.set([CtyValue.string("hello").marked(1)]).marked(2), .index(.null(.string)), nil,
        "at step 0: set does not contain the requested element"
      ),
      (
        CtyValue.set([CtyValue.null(.string).marked(1)]).marked(2), .index(.null(.string)),
        CtyValue.null(.string).marked(1).marked(2), nil
      ),
      (
        CtyValue.set([CtyValue.string("hello").marked(1)]).marked(2), .index(.unknown(.string)),
        CtyValue.unknown(.string).marked(1).marked(2), nil
      ),
      (
        CtyValue.unknown(.set(.string)).marked(2), .index(.string("hello")),
        CtyValue.unknown(.string).marked(2), nil
      ),
      (
        CtyValue.null(.set(.string)).marked(2), .index(.string("hello")), nil,
        "at step 0: cannot index a null value"
      ),
    ]

  @Test("TestPathApply", arguments: applyCases)
  func pathApply(start: CtyValue, path: CtyPath, want: CtyValue?, wantError: String?) {
    do throws(CtyError) {
      let got = try path.apply(to: start)
      if let wantError {
        Issue.record("succeeded, but want error \(wantError)")
      } else if let want {
        #expect(got == want, "wrong result\ngot:  \(got)\nwant: \(want)")
      }
    } catch {
      #expect(error.message == wantError)
    }
  }

  static let equalsCases: [(id: Int, a: CtyPath, b: CtyPath, equal: Bool, prefix: Bool)] = try! [
    (0, [], [], true, true),
    (1, CtyPath([]), CtyPath([]), true, true),
    (
      3, [.attribute("attr"), .index(.unknown(.string)), .attribute("attr")],
      [.attribute("attr"), .index(.string("key")), .attribute("attr")], false, false
    ),
    (
      4, [.attribute("attr"), .index(.list([.unknown(.string)])), .attribute("attr")],
      [.attribute("attr"), .index(.list([.string("known")])), .attribute("attr")], false, false
    ),
    (
      5, [.attribute("attr"), .index(.unknown(.string))],
      [.attribute("attr"), .index(.string("known")), .attribute("attr")], false, false
    ),
    (
      6, [.attribute("attr"), .index(.string("known"))],
      [.attribute("attr"), .index(.string("known")), .attribute("attr")], false, false
    ),
    (
      7, [.attribute("attr"), .index(.string("known")), .attribute("attr")],
      [.attribute("attr"), .index(.string("known"))], false, true
    ),
    (
      8, [.attribute("attr"), .index(.unknown(.string))],
      [.attribute("attr"), .index(.unknown(.string))], true, true
    ),
    (
      9, [.attribute("attr"), .index(.number(0.0)), .attribute("attr")],
      [.attribute("attr"), .index(.number(0)), .attribute("attr")], true, true
    ),
    (
      10, [.attribute("attr"), .index(.number(1)), .attribute("attr")],
      [.attribute("attr"), .index(.number(0)), .attribute("attr")], false, false
    ),
    // The convenience methods.
    (11, [.attribute("attr")], .attribute("attr"), true, true),
    (12, [.index(.number(0))], .index(CtyValue.number(0)), true, true),
    (13, [.index(.number(0))], .index(0), true, true),
    (14, [.index(.string("key"))], .index("key"), true, true),
    (
      15, [.attribute("attr"), .index(.number(0))], CtyPath.attribute("attr").appendingIndex(0),
      true, true
    ),
    (
      16, [.attribute("attr"), .index(.string("key"))],
      CtyPath.attribute("attr").appendingIndex("key"),
      true, true
    ),
  ]

  @Test("TestPathEquals", arguments: equalsCases)
  func pathEquals(id: Int, a: CtyPath, b: CtyPath, equal: Bool, prefix: Bool) {
    #expect((a == b) == equal)
    #expect(a.hasPrefix(b) == prefix)
  }

  // The last step of a path.
  @Test func lastStep() throws {
    let value = try CtyValue.object(["a": .list([.string("x")])])
    let empty = try CtyPath().lastStep(of: value)
    #expect(empty.value == value)
    #expect(empty.step == nil)

    let last = try CtyPath.attribute("a").appendingIndex(0).lastStep(of: value)
    #expect(try last.value == .list([.string("x")]))
    #expect(last.step == .index(.number(0)))

    #expect(throws: CtyError("at step 0: object has no attribute \"b\"")) {
      try CtyPath.attribute("b").appendingIndex(0).lastStep(of: value)
    }
  }

  @Test func description() {
    #expect(CtyPath().description == "")
    let path = CtyPath.attribute("a").appendingIndex(0).appendingIndex("k")
    #expect(path.description == #".a[0]["k"]"#)
    #expect(path.debugDescription == #"CtyPath(.a[0]["k"])"#)
    #expect(CtyPathStep.attribute("a\"b").description == #"."a\"b""#)
  }

  // Path errors with formatted messages.
  @Test func pathErrorWithMessage() {
    let error = CtyPathError(path: .attribute("a"), message: "boom")
    #expect(error.path == .attribute("a"))
    #expect(
      error.description == ".a: boom"
        && error.message == "boom")
    let wrapped = CtyPathError(path: .index(0), error)
    #expect(wrapped.path == CtyPath.index(0).appendingAttribute("a"))
    #expect(wrapped.description == "[0].a: boom")
  }
}
