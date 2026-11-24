import Cty
import Testing

@Suite struct MarksTests {
  static let isMarkedCases: [(CtyValue, Bool)] = try! [
    (.string("a"), false),
    (.number(1).marked("a"), true),
    (.list([.number(1), .number(2)]), false),
    (.list([.number(1), .number(2).marked("a")]), false),
    (.list([.number(1), .number(2)]).marked("a"), true),
  ]

  @Test("TestIsMarked", arguments: isMarkedCases.enumerated().map { $0 })
  func isMarked(index: Int, test: (value: CtyValue, want: Bool)) {
    #expect(test.value.isMarked == test.want)
  }

  @Test("TestValueMarks")
  func valueMarks() throws {
    var v = CtyValue.true
    let v1 = v.marked(1)
    let v2 = v.marked(2)

    #expect(v.marks == CtyValueMarks())
    #expect(v1.marks == CtyValueMarks(1))
    #expect(v2.marks == CtyValueMarks(2))

    let v12 = CtyValue.false.withSameMarks(as: v, v1, v2)
    #expect(v12.marks == CtyValueMarks(1, 2))

    let v12Again = v12.marked(1)
    #expect(v12Again.marks == CtyValueMarks(1, 2))

    let v1234 = v12.withMarks(CtyValueMarks(2, 3, 4))
    #expect(v1234.marks == CtyValueMarks(1, 2, 3, 4))
    #expect(v1234.hasMark(2))
    #expect(!v1234.hasMark(5))

    let marks1234: CtyValueMarks
    (v, marks1234) = v1234.unmarked()
    #expect(v.marks == CtyValueMarks())
    #expect(marks1234 == CtyValueMarks(1, 2, 3, 4))
    #expect(v == .false)

    // A more realistic case with a few operations.
    let a = CtyValue.number(2).marked("a")
    let b = CtyValue.number(5).marked("b")
    let c = CtyValue.number(1).marked("c")
    let d = CtyValue.number(12).marked("d")
    let result = try a.multiplied(by: b).subtracting(c).isGreaterThanOrEqual(to: d)
    #expect(result == CtyValue.false.withMarks(CtyValueMarks("a", "b", "c", "d")))

    // Unmark the result with its paths, then mark it again.
    let (unmarkedResult, pathMarks) = result.unmarkedWithPaths()
    let remarked = unmarkedResult.withMarks(at: pathMarks)
    #expect(remarked == CtyValue.false.withMarks(CtyValueMarks("a", "b", "c", "d")))

    // Paths that the value does not have give the unmarked value.
    let markedWithNoPaths = unmarkedResult.withMarks(at: [
      CtyPathValueMarks(path: .index(0), marks: CtyValueMarks("z"))
    ])
    #expect(markedWithNoPaths == .false)
  }

  @Test("TestValueMarksInsert")
  func valueMarksInsert() {
    var marks = CtyValueMarks(0)
    marks.insert(contentsOf: [2, 1])
    #expect(marks.contains(0))
    #expect(marks.contains(1))
    #expect(marks.contains(2))
    #expect(marks.count == 3)
  }

  @Test("TestMarks")
  func marks() {
    // Single mark
    var value = CtyValue.string("foo").marked("a")
    #expect(value.marks == CtyValueMarks("a"))
    var marks: CtyValueMarks
    (value, marks) = value.unmarked()
    #expect(!value.isMarked)
    #expect(marks == CtyValueMarks("a"))

    // Multiple marks
    value = value.withMarks(CtyValueMarks("a", "b", "c"))
    #expect(value.marks == CtyValueMarks("a", "b", "c"))
    (value, marks) = value.unmarked()
    #expect(!value.isMarked)
    #expect(marks == CtyValueMarks("a", "b", "c"))

    // Multiple marks, applied separately
    value = value.marked("a").marked("b")
    #expect(value.marks == CtyValueMarks("a", "b"))
    (value, marks) = value.unmarked()
    #expect(!value.isMarked)
    #expect(marks == CtyValueMarks("a", "b"))
  }

  static let containsMarkedCases: [(CtyValue, Bool)] = try! [
    (.string("a"), false),
    (.number(1).marked("a"), true),
    (.list([.number(1), .number(2)]), false),
    (.list([.number(1), .number(2).marked("a")]), true),
    (.list([.number(1), .number(2)]).marked("a"), true),
    (.emptyList(of: .string).marked("c"), true),
    (.map(["a": CtyValue.string("b").marked("c"), "x": CtyValue.string("y").marked("z")]), true),
    (.tuple([.number(1).marked("a"), CtyValue.string("y").marked("z")]), true),
    (.set([.number(1).marked("a"), .number(2).marked("z")]), true),
    (
      .object([
        "x": .list([.number(1).marked("a"), .number(2)]),
        "y": .string("y"),
        "z": .bool(true),
      ]), true
    ),
  ]

  @Test("TestContainsMarked", arguments: containsMarkedCases.enumerated().map { $0 })
  func containsMarks(index: Int, test: (value: CtyValue, want: Bool)) {
    #expect(test.value.containsMarks == test.want)
  }

  // The names are the IDs of the cases, in the `%#v` form of the values.
  static let pathValueMarksEqualCases: [(String, CtyPathValueMarks, CtyPathValueMarks, Bool)] = [
    (
      #"Comparing cty.PathValueMarks{Path:cty.Path{cty.IndexStep{Key:cty.NumberIntVal(0)}}, Marks:cty.NewValueMarks("a")} to cty.PathValueMarks{Path:cty.Path{cty.IndexStep{Key:cty.NumberIntVal(0)}}, Marks:cty.NewValueMarks("a")}"#,
      CtyPathValueMarks(path: .index(0), marks: CtyValueMarks("a")),
      CtyPathValueMarks(path: .index(0), marks: CtyValueMarks("a")),
      true
    ),
    (
      #"Comparing cty.PathValueMarks{Path:cty.Path{cty.IndexStep{Key:cty.StringVal("p")}}, Marks:cty.NewValueMarks(123)} to cty.PathValueMarks{Path:cty.Path{cty.IndexStep{Key:cty.StringVal("p")}}, Marks:cty.NewValueMarks(123)}"#,
      CtyPathValueMarks(path: .index("p"), marks: CtyValueMarks(123)),
      CtyPathValueMarks(path: .index("p"), marks: CtyValueMarks(123)),
      true
    ),
    (
      #"Comparing cty.PathValueMarks{Path:cty.Path{cty.IndexStep{Key:cty.NumberIntVal(0)}}, Marks:cty.NewValueMarks("a")} to cty.PathValueMarks{Path:cty.Path{cty.IndexStep{Key:cty.NumberIntVal(1)}}, Marks:cty.NewValueMarks("a")}"#,
      CtyPathValueMarks(path: .index(0), marks: CtyValueMarks("a")),
      CtyPathValueMarks(path: .index(1), marks: CtyValueMarks("a")),
      false
    ),
    (
      #"Comparing cty.PathValueMarks{Path:cty.Path{cty.IndexStep{Key:cty.NumberIntVal(0)}}, Marks:cty.NewValueMarks("a")} to cty.PathValueMarks{Path:cty.Path{cty.IndexStep{Key:cty.NumberIntVal(0)}}, Marks:cty.NewValueMarks("b")}"#,
      CtyPathValueMarks(path: .index(0), marks: CtyValueMarks("a")),
      CtyPathValueMarks(path: .index(0), marks: CtyValueMarks("b")),
      false
    ),
    (
      #"Comparing cty.PathValueMarks{Path:cty.Path{cty.IndexStep{Key:cty.NumberIntVal(0)}}, Marks:cty.NewValueMarks("a")} to cty.PathValueMarks{Path:cty.Path{cty.IndexStep{Key:cty.NumberIntVal(1)}}, Marks:cty.NewValueMarks("b")}"#,
      CtyPathValueMarks(path: .index(0), marks: CtyValueMarks("a")),
      CtyPathValueMarks(path: .index(1), marks: CtyValueMarks("b")),
      false
    ),
  ]

  @Test("TestPathValueMarksEqual", arguments: pathValueMarksEqualCases)
  func pathValueMarksEqual(
    name: String, original: CtyPathValueMarks, compare: CtyPathValueMarks, want: Bool
  ) {
    #expect((original == compare) == want)
  }

  static let unmarkDeepCases: [(String, CtyValue, CtyValue, CtyValueMarks)] = try! [
    ("unmarked string", .string("a"), .string("a"), CtyValueMarks()),
    ("marked number", .number(1).marked("a"), .number(1), CtyValueMarks("a")),
    (
      "unmarked list", .list([.number(1), .number(2)]), .list([.number(1), .number(2)]),
      CtyValueMarks()
    ),
    (
      "list with some elements marked", .list([.number(1).marked("a"), .number(2)]),
      .list([.number(1), .number(2)]), CtyValueMarks("a")
    ),
    (
      "marked list with all elements marked",
      .list([.number(1).marked("a"), .number(2).marked("b")]).marked("c"),
      .list([.number(1), .number(2)]), CtyValueMarks("a", "b", "c")
    ),
    (
      "marked empty list", .emptyList(of: .string).marked("c"), .emptyList(of: .string),
      CtyValueMarks("c")
    ),
    (
      "map with elements marked",
      .map(["a": CtyValue.string("b").marked("c"), "x": CtyValue.string("y").marked("z")]),
      .map(["a": .string("b"), "x": .string("y")]), CtyValueMarks("c", "z")
    ),
    (
      "tuple with elements marked",
      .tuple([.number(1).marked("a"), CtyValue.string("y").marked("z")]),
      .tuple([.number(1), .string("y")]), CtyValueMarks("a", "z")
    ),
    (
      "set with elements marked", .set([.number(1).marked("a"), .number(2).marked("z")]),
      .set([.number(1), .number(2)]), CtyValueMarks("a", "z")
    ),
    (
      "complex marked object with lots of marks",
      .object([
        "x": .list([.number(3).marked("a"), .number(5).marked("b")])
          .withMarks(CtyValueMarks("c", "d")),
        "y": CtyValue.string("y").marked("e"),
        "z": CtyValue.bool(true).marked("f"),
      ]).marked("g"),
      .object([
        "x": .list([.number(3), .number(5)]),
        "y": .string("y"),
        "z": .bool(true),
      ]),
      CtyValueMarks("a", "b", "c", "d", "e", "f", "g")
    ),
  ]

  @Test("TestUnmarkDeep", arguments: unmarkDeepCases)
  func unmarkDeep(name: String, value: CtyValue, want: CtyValue, wantMarks: CtyValueMarks) {
    let (got, marks) = value.unmarked(.recursive)
    #expect(got == want)
    #expect(marks == wantMarks)
  }

  static let pathValueMarksCases: [(String, CtyValue, CtyValue, [CtyPathValueMarks])] = try! [
    ("unmarked string", .string("a"), .string("a"), []),
    (
      "marked number", .number(1).marked("a"), .number(1),
      [CtyPathValueMarks(path: [], marks: CtyValueMarks("a"))]
    ),
    (
      "list with some elements marked", .list([.number(1).marked("a"), .number(2)]),
      .list([.number(1), .number(2)]),
      [CtyPathValueMarks(path: .index(0), marks: CtyValueMarks("a"))]
    ),
    (
      "marked list with all elements marked",
      .list([.number(1).marked("a"), .number(2).marked("b")]).marked("c"),
      .list([.number(1), .number(2)]),
      [
        CtyPathValueMarks(path: [], marks: CtyValueMarks("c")),
        CtyPathValueMarks(path: .index(0), marks: CtyValueMarks("a")),
        CtyPathValueMarks(path: .index(1), marks: CtyValueMarks("b")),
      ]
    ),
    (
      "marked empty list", .emptyList(of: .string).marked("c"), .emptyList(of: .string),
      [CtyPathValueMarks(path: [], marks: CtyValueMarks("c"))]
    ),
    (
      "map with elements marked",
      .map(["a": CtyValue.string("b").marked("c"), "x": CtyValue.string("y").marked("z")]),
      .map(["a": .string("b"), "x": .string("y")]),
      [
        CtyPathValueMarks(path: .index("a"), marks: CtyValueMarks("c")),
        CtyPathValueMarks(path: .index("x"), marks: CtyValueMarks("z")),
      ]
    ),
    (
      "tuple with elements marked",
      .tuple([
        .number(1).marked("a"), CtyValue.string("y").marked("z"),
        CtyValue.object(["x": .true]).marked("o"),
      ]),
      .tuple([.number(1), .string("y"), .object(["x": .true])]),
      [
        CtyPathValueMarks(path: .index(0), marks: CtyValueMarks("a")),
        CtyPathValueMarks(path: .index(1), marks: CtyValueMarks("z")),
        CtyPathValueMarks(path: .index(2), marks: CtyValueMarks("o")),
      ]
    ),
    (
      "set with elements marked", .set([.number(1).marked("a"), .number(2).marked("z")]),
      .set([.number(1), .number(2)]),
      [CtyPathValueMarks(path: [], marks: CtyValueMarks("a", "z"))]
    ),
    (
      "complex marked object with lots of marks",
      .object([
        "x": .list([.number(3).marked("a"), .number(5).marked("b")])
          .withMarks(CtyValueMarks("c", "d")),
        "y": CtyValue.string("y").marked("e"),
        "z": CtyValue.bool(true).marked("f"),
      ]).marked("g"),
      .object([
        "x": .list([.number(3), .number(5)]),
        "y": .string("y"),
        "z": .bool(true),
      ]),
      [
        CtyPathValueMarks(path: [], marks: CtyValueMarks("g")),
        CtyPathValueMarks(path: .attribute("x"), marks: CtyValueMarks("c", "d")),
        CtyPathValueMarks(
          path: CtyPath.attribute("x").appendingIndex(0), marks: CtyValueMarks("a")),
        CtyPathValueMarks(
          path: CtyPath.attribute("x").appendingIndex(1), marks: CtyValueMarks("b")),
        CtyPathValueMarks(path: .attribute("y"), marks: CtyValueMarks("e")),
        CtyPathValueMarks(path: .attribute("z"), marks: CtyValueMarks("f")),
      ]
    ),
    (
      "path array reuse regression test",
      .object([
        "environment": .list([
          .object([
            "variables": .map([
              "bar": CtyValue.string("secret").marked("sensitive"),
              "foo": CtyValue.string("secret").marked("sensitive"),
            ])
          ])
        ])
      ]),
      .object([
        "environment": .list([
          .object(["variables": .map(["bar": .string("secret"), "foo": .string("secret")])])
        ])
      ]),
      [
        CtyPathValueMarks(
          path: CtyPath.attribute("environment").appendingIndex(0).appendingAttribute("variables")
            .appendingIndex("bar"),
          marks: CtyValueMarks("sensitive")),
        CtyPathValueMarks(
          path: CtyPath.attribute("environment").appendingIndex(0).appendingAttribute("variables")
            .appendingIndex("foo"),
          marks: CtyValueMarks("sensitive")),
      ]
    ),
  ]

  @Test("TestPathValueMarks", arguments: pathValueMarksCases)
  func pathValueMarks(
    name: String, marked: CtyValue, unmarked: CtyValue, pathMarks: [CtyPathValueMarks]
  ) {
    do {
      let (got, gotPathMarks) = marked.unmarkedWithPaths()
      #expect(got == unmarked)
      #expect(gotPathMarks.count == pathMarks.count)
      for want in pathMarks {
        #expect(gotPathMarks.contains(want), "missing \(want)")
      }
    }
    do {
      #expect(unmarked.withMarks(at: pathMarks) == marked)
    }
  }

  @Test("TestReapplyMarks")
  func reapplyMarks() {
    // Re-applying the same marks to an object value should not change the
    // result.
    let object = CtyValue.object([
      "nested": .object(["attr": .string("not directly marked")])
    ])
    let pathMarks = [CtyPathValueMarks(path: .attribute("nested"), marks: CtyValueMarks("mark"))]
    let first = object.withMarks(at: pathMarks)
    let second = first.withMarks(at: pathMarks)
    #expect(first == second)
  }

  @Test("TestHasMarkDeep")
  func hasMarkDeep() {
    let object = CtyValue.object([
      "nested": .object(["marked": CtyValue.true.marked("boop")])
    ])
    #expect(object.hasMark("boop", depth: .recursive))
  }

  @Test("TestValueMarksOfType")
  func valueMarksOfType() {
    do {
      let object = CtyValue.object([
        "nested": .object([
          "marked 1": CtyValue.true.marked("nested"),
          "marked 2": CtyValue.true.marked(2),
        ])
      ]).marked("shallow").marked(2)
      #expect(object.marks(ofType: String.self) == ["shallow"])
    }
    do {
      let object = CtyValue.object([
        "nested": .object([
          "marked 1": CtyValue.true.marked("nested"),
          "marked 2": CtyValue.true.marked(2),
        ])
      ])
      #expect(object.marks(ofType: String.self) == [])
    }
  }

  @Test("TestValueMarksOfTypeDeep")
  func valueMarksOfTypeDeep() {
    let object = CtyValue.object([
      "nested": .object([
        "marked 1": CtyValue.true.marked("boop"),
        "marked 2": CtyValue.true.marked(2),
      ])
    ])
    #expect(object.marks(ofType: String.self, depth: .recursive) == ["boop"])
  }

  // The walks of marks work on values nested deeper than a
  // recursive walk can handle.
  @Test func marksOfDeeplyNestedValues() throws {
    var value = CtyValue.string("deep").marked("deep")
    var steps: [CtyPathStep] = []
    for i in 0..<100_000 {
      value = try i % 2 == 0 ? .list([value]) : .object(["a": value])
      steps.append(i % 2 == 0 ? .index(.number(0)) : .attribute("a"))
    }
    let path = CtyPath(steps.reversed())
    #expect(value.containsMarks)
    #expect(value.hasMark("deep", depth: .recursive))
    #expect(value.marks(ofType: String.self, depth: .recursive) == ["deep"])
    let (unmarked, pathMarks) = value.unmarkedWithPaths()
    #expect(!unmarked.containsMarks)
    #expect(pathMarks == [CtyPathValueMarks(path: path, marks: CtyValueMarks("deep"))])
    #expect(unmarked.withMarks(at: pathMarks) == value)
  }
}
