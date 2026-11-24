import Cty
import CtyStdlib
import TestSupport
import Testing

/// A case of the collection tests: the arguments of a call, and its result
/// or its error. The initializers take the fields of a case in the order
/// of the tables.
private struct Case: Sendable {
  enum Outcome: Sendable {
    case value(CtyValue)
    case error
    case errorMessage(String)
  }

  /// The name of a case, in a table that names its cases.
  var name: String?
  let args: [CtyValue]
  /// The arguments as Go `%#v` prints them.
  var argDescriptions: [String]
  let outcome: Outcome

  init(name: String? = nil, args: [CtyValue], outcome: Outcome) {
    self.name = name
    self.args = args
    self.argDescriptions = args.map(\.debugDescription)
    self.outcome = outcome
  }

  init(_ a: CtyValue, _ want: CtyValue) {
    self.init(args: [a], outcome: .value(want))
  }

  init(_ a: CtyValue, _ b: CtyValue, _ want: CtyValue) {
    self.init(args: [a, b], outcome: .value(want))
  }

  init(_ a: CtyValue, _ b: CtyValue, _ c: CtyValue, _ want: CtyValue) {
    self.init(args: [a, b, c], outcome: .value(want))
  }

  init(_ a: CtyValue, _ b: CtyValue, _ want: CtyValue?, _ error: String) {
    self.init(args: [a, b], outcome: Self.outcome(want, error))
  }

  init(_ a: CtyValue, _ b: CtyValue, _ want: CtyValue?, _ fails: Bool) {
    self.init(args: [a, b], outcome: Self.outcome(want, fails))
  }

  init(_ args: [CtyValue], _ want: CtyValue?, _ fails: Bool) {
    self.init(args: args, outcome: Self.outcome(want, fails))
  }

  init(_ name: String, _ args: [CtyValue], _ want: CtyValue?, _ fails: Bool) {
    self.init(name: name, args: args, outcome: Self.outcome(want, fails))
  }

  /// A case with one argument. For a nil argument, the case passes a null
  /// value of the dynamic pseudo-type, which the call rejects, and names
  /// the argument `cty.NilVal`.
  init(_ a: CtyValue?, _ want: CtyValue?, _ error: String) {
    self.init(args: [a ?? .null(.dynamic)], outcome: Self.outcome(want, error))
    if a == nil { argDescriptions = ["cty.NilVal"] }
  }

  init(_ args: [CtyValue], _ want: CtyValue?, _ error: String) {
    self.init(args: args, outcome: Self.outcome(want, error))
  }

  init(input: CtyValue, start: CtyValue, end: CtyValue, want: CtyValue, err: String) {
    self.init(args: [input, start, end], outcome: Self.outcome(want, err))
  }

  private static func outcome(_ want: CtyValue?, _ error: String) -> Outcome {
    error.isEmpty ? .value(want!) : .errorMessage(error)
  }

  private static func outcome(_ want: CtyValue?, _ fails: Bool) -> Outcome {
    fails ? .error : .value(want!)
  }
}

/// A case with its test name.
struct Named: Sendable, CustomTestStringConvertible {
  fileprivate let id: String
  fileprivate let test: Case

  var testDescription: String { id }

  /// Runs the call and checks its result or its error.
  func check(
    sourceLocation: SourceLocation = #_sourceLocation, _ call: ([CtyValue]) throws -> CtyValue
  ) {
    switch test.outcome {
    case .value(let want):
      expectResult(want, sourceLocation: sourceLocation) { try call(test.args) }
    case .error:
      #expect(throws: (any Error).self, "succeeded; want error", sourceLocation: sourceLocation) {
        try call(test.args)
      }
    case .errorMessage(let message):
      do {
        let got = try call(test.args)
        Issue.record(
          "succeeded with \(got.debugDescription); want error", sourceLocation: sourceLocation)
      } catch {
        #expect(errorText(error) == message, "wrong error", sourceLocation: sourceLocation)
      }
    }
  }
}

/// Names the cases: a repeated name gets `#01`, `#02`
/// and so on.
private func namedCases(_ cases: [Case], _ name: (Case) -> String) -> [Named] {
  var seen: [String: Int] = [:]
  return cases.map { test in
    var id = name(test)
    if let count = seen[id] {
      seen[id] = count + 1
      id += "#" + (count < 9 ? "0" : "") + String(count + 1)
    } else {
      seen[id] = 0
    }
    return Named(id: id, test: test)
  }
}

/// The values as Go `%#v` prints a `[]cty.Value`.
private func listSyntax(_ values: [String]) -> String {
  "[]cty.Value{\(values.joined(separator: ", "))}"
}

// The values that the TestElement table shares.

private let listOfStrings = try! CtyValue.list([
  .string("the"),
  .string("quick"),
  .string("brown"),
  .string("fox"),
])
private let listOfInts = try! CtyValue.list([
  .number(1),
  .number(2),
  .number(3),
  .number(4),
])
private let listWithUnknown = try! CtyValue.list([
  .string("the"),
  .string("quick"),
  .string("brown"),
  .unknown(.string),
])
private let listWithMarks = try! CtyValue.list([
  .string("the"),
  .string("quick"),
  .string("brown").marked("fox"),
  .unknown(.string),
])
private let tuple = CtyValue.tuple([
  .string("the"),
  .unknown(.string),
  .string("brown"),
  .false,
])
private let unknownTuple = CtyValue.unknown(
  .tuple([
    .string,
    .string,
    .string,
    .bool,
  ]))

private func mustParseNumber(_ text: String) -> CtyValue {
  // The tests parse only valid numbers.
  try! CtyValue.number(parsing: text)
}

private let hasIndexCases = try! namedCases([
  Case(
    .emptyList(of: .number),
    .number(2),
    .false
  ),
  Case(
    .list([.true]),
    .number(0),
    .true
  ),
  Case(
    .list([.true]),
    .string("hello"),
    .false
  ),
  Case(
    .emptyMap(of: .bool),
    .string("hello"),
    .false
  ),
  Case(
    .map(["hello": .true]),
    .string("hello"),
    .true
  ),
  Case(
    .emptyTuple,
    .string("hello"),
    .false
  ),
  Case(
    .emptyTuple,
    .number(0),
    .false
  ),
  Case(
    .tuple([.true]),
    .number(0),
    .true
  ),
  Case(
    .emptyList(of: .number),
    .unknown(.number),
    .unknown(.bool).refinedAsNotNull()
  ),
  Case(
    .unknown(.list(.bool)),
    .unknown(.number),
    .unknown(.bool).refinedAsNotNull()
  ),
  Case(
    .emptyList(of: .number),
    .dynamic,
    .unknown(.bool).refinedAsNotNull()
  ),
  Case(
    .dynamic,
    .dynamic,
    .unknown(.bool).refinedAsNotNull()
  ),
]) { test in
  let a = test.argDescriptions
  return "TestHasIndex/HasIndex(\(a[0]),\(a[1]))"
}

@Test("TestHasIndex", arguments: hasIndexCases)
func hasIndex(_ test: Named) {
  test.check { try CtyFunction.hasIndex.call($0) }
}

private let chunklistCases = try! namedCases([
  Case(
    .emptyList(of: .string),
    .number(2),
    .emptyList(of: .list(.string)),
    ""
  ),
  Case(
    .unknown(.list(.string)),
    .number(2),
    .unknown(.list(.list(.string))).refinedAsNotNull(),
    ""
  ),
  Case(
    .list([
      .string("a")
    ]),
    .number(2),
    .list([
      .list([
        .string("a")
      ])
    ]),
    ""
  ),
  Case(
    .list([
      .string("a").marked("b")
    ]),
    .number(2),
    .list([
      .list([
        .string("a").marked("b")
      ])
    ]),
    ""
  ),
  Case(
    .list([
      .string("a")
    ]).marked("a"),
    .number(2),
    .list([
      .list([
        .string("a")
      ])
    ]).marked("a"),
    ""
  ),
  Case(
    .list([
      .string("a").marked("b")
    ]).marked("a"),
    .number(2),
    .list([
      .list([
        .string("a").marked("b")
      ])
    ]).marked("a"),
    ""
  ),
  Case(
    .list([
      .unknown(.string)
    ]),
    .number(2),
    .list([
      .list([
        .unknown(.string)
      ])
    ]),
    ""
  ),
  Case(
    .list([
      .string("a"),
      .string("b"),
    ]),
    .number(2),
    .list([
      .list([
        .string("a"),
        .string("b"),
      ])
    ]),
    ""
  ),
  Case(  // Multiple result elements, one shorter
    .list([
      .string("a"),
      .string("b"),
      .string("c"),
    ]),
    .number(2),
    .list([
      .list([
        .string("a"),
        .string("b"),
      ]),
      .list([
        .string("c")
      ]),
    ]),
    ""
  ),
  Case(  // Multiple result elements, all "full"
    .list([
      .string("a"),
      .string("b"),
      .string("c"),
      .string("d"),
      .string("e"),
      .string("f"),
    ]),
    .number(2),
    .list([
      .list([
        .string("a"),
        .string("b"),
      ]),
      .list([
        .string("c"),
        .string("d"),
      ]),
      .list([
        .string("e"),
        .string("f"),
      ]),
    ]),
    ""
  ),
  Case(  // We treat length zero as infinite length
    .list([
      .string("a")
    ]),
    .zero,
    .list([
      .list([
        .string("a")
      ])
    ]),
    ""
  ),
  Case(
    .list([
      .string("a")
    ]).marked("a"),
    .zero,
    .list([
      .list([
        .string("a")
      ])
    ]).marked("a"),
    ""
  ),
  Case(
    .list([
      .string("a")
    ]),
    .zero.marked("a"),
    .list([
      .list([
        .string("a")
      ])
    ]).marked("a"),
    ""
  ),
  Case(
    .list([
      .string("a").marked("b")
    ]),
    .zero,
    .list([
      .list([
        .string("a").marked("b")
      ])
    ]),
    ""
  ),
  Case(
    .emptyList(of: .string),
    .number(-1),
    nil,
    "the size argument must be positive"
  ),
  Case(
    .emptyList(of: .string),
    .positiveInfinity,
    nil,
    "invalid size: value must be a whole number, between \(Int.min) and \(Int.max)"
  ),
  Case(
    .emptyList(of: .string),
    .number(1.5),
    nil,
    "invalid size: value must be a whole number, between \(Int.min) and \(Int.max)"
  ),
]) { test in
  let a = test.argDescriptions
  return "TestChunklist/Chunklist(\(a[0]), \(a[1]))"
}

@Test("TestChunklist", arguments: chunklistCases)
func chunklist(_ test: Named) {
  test.check { try CtyFunction.chunkList.call($0) }
}

private let containsCases = try! namedCases([
  Case(
    listOfStrings,
    .string("the"),
    .bool(true),
    false
  ),
  Case(
    listWithUnknown,
    .string("the"),
    .bool(true),
    false
  ),
  Case(
    listWithUnknown,
    .string("orange"),
    .unknown(.bool).refinedAsNotNull(),
    false
  ),
  Case(
    listOfStrings,
    .string("penguin"),
    .bool(false),
    false
  ),
  Case(
    listOfInts,
    .number(1),
    .bool(true),
    false
  ),
  Case(
    listOfInts,
    .number(42),
    .bool(false),
    false
  ),
  Case(
    listOfInts,
    .string("1"),
    .bool(false),
    false
  ),
  Case(  // Check a list with an unknown value
    .list([
      .unknown(.string),
      .string("quick"),
      .string("brown"),
      .string("fox"),
    ]),
    .string("quick"),
    .bool(true),
    false
  ),
  Case(
    .list([
      .unknown(.string),
      .string("brown"),
      .string("fox"),
    ]),
    .string("quick"),
    .unknown(.bool).refinedAsNotNull(),
    false
  ),
  Case(  // set val
    .set([
      .string("quick"),
      .string("brown"),
      .string("fox"),
    ]),
    .string("quick"),
    .bool(true),
    false
  ),
  Case(
    .set([
      .unknown(.string),
      .string("brown"),
      .string("fox"),
    ]),
    .string("quick"),
    .unknown(.bool).refinedAsNotNull(),
    false
  ),
  Case(  // nested unknown
    .list([
      .object([
        "a": .unknown(.string)
      ])
    ]),
    .object([
      "a": .string("b")
    ]),
    .unknown(.bool).refinedAsNotNull(),
    false
  ),
  Case(  // tuple val
    .tuple([
      .string("quick"),
      .string("brown"),
      .number(3),
    ]),
    .number(3),
    .bool(true),
    false
  ),
]) { test in
  let a = test.argDescriptions
  return "TestContains/contains(\(a[0]), \(a[1]))"
}

@Test("TestContains", arguments: containsCases)
func contains(_ test: Named) {
  test.check { try CtyFunction.contains.call($0) }
}

private let mergeCases = try! namedCases([
  Case(
    [
      .map([
        "a": .string("b")
      ]),
      .map([
        "c": .string("d")
      ]),
    ],
    .map([
      "a": .string("b"),
      "c": .string("d"),
    ]),
    false
  ),
  Case(  // handle unknowns
    [
      .map([
        "a": .unknown(.string)
      ]),
      .map([
        "c": .string("d")
      ]),
    ],
    .map([
      "a": .unknown(.string),
      "c": .string("d"),
    ]),
    false
  ),
  Case(  // handle null map
    [
      .null(.map(.string)),
      .map([
        "c": .string("d")
      ]),
    ],
    .map([
      "c": .string("d")
    ]),
    false
  ),
  Case(  // all inputs are null
    [
      .null(.map(.string)),
      .null(
        .object([
          "a": .list(.string)
        ])),
    ],
    .emptyObject,
    false
  ),
  Case(  // single null object with attributes
    [
      .null(
        .object([
          "a": .string
        ]))
    ],
    .emptyObject,
    false
  ),
  Case(  // multible null objects with the same attributes
    [
      .null(
        .object([
          "a": .string
        ])),
      .null(
        .object([
          "a": .string
        ])),
    ],
    .emptyObject,
    false
  ),
  Case(  // multible null objects with the differing attributes
    [
      .null(
        .object([
          "a": .string
        ])),
      .null(
        .object([
          "b": .string
        ])),
    ],
    .emptyObject,
    false
  ),
  Case(  // mixture of null and non-null objects of the same type
    [
      .null(
        .object([
          "a": .string
        ])),
      .object([
        "a": .string("a value")
      ]),
    ],
    .object([
      "a": .string("a value")
    ]),
    false
  ),
  Case(  // single empty map
    [
      .emptyMap(of: .string)
    ],
    .emptyMap(of: .string),
    false
  ),
  Case(  // handle null object
    [
      .map([
        "c": .string("d")
      ]),
      .null(
        .object([
          "a": .list(.string)
        ])),
    ],
    .object([
      "c": .string("d")
    ]),
    false
  ),
  Case(  // handle unknowns
    [
      .unknown(.map(.string)),
      .map([
        "c": .string("d")
      ]),
    ],
    .unknown(.map(.string)).refinedAsNotNull(),
    false
  ),
  Case(  // handle dynamic unknown
    [
      .unknown(.dynamic),
      .map([
        "c": .string("d")
      ]),
    ],
    .dynamic,
    false
  ),
  Case(  // merge with conflicts is ok, last in wins
    [
      .map([
        "a": .string("b"),
        "c": .string("d"),
      ]),
      .map([
        "a": .string("x")
      ]),
    ],
    .map([
      "a": .string("x"),
      "c": .string("d"),
    ]),
    false
  ),
  Case(  // only accept maps
    [
      .map([
        "a": .string("b"),
        "c": .string("d"),
      ]),
      .list([
        .string("a"),
        .string("x"),
      ]),
    ],
    nil,
    true
  ),

  Case(  // argument error, for a null type
    [
      .map([
        "a": .string("b")
      ]),
      .null(.string),
    ],
    nil,
    true
  ),
  Case(  // merge maps of maps
    [
      .map([
        "a": .map([
          "b": .string("c")
        ])
      ]),
      .map([
        "d": .map([
          "e": .string("f")
        ])
      ]),
    ],
    .map([
      "a": .map([
        "b": .string("c")
      ]),
      "d": .map([
        "e": .string("f")
      ]),
    ]),
    false
  ),
  Case(  // map of lists
    [
      .map([
        "a": .list([
          .string("b"),
          .string("c"),
        ])
      ]),
      .map([
        "d": .list([
          .string("e"),
          .string("f"),
        ])
      ]),
    ],
    .map([
      "a": .list([
        .string("b"),
        .string("c"),
      ]),
      "d": .list([
        .string("e"),
        .string("f"),
      ]),
    ]),
    false
  ),
  Case(  // merge map of various kinds
    [
      .map([
        "a": .list([
          .string("b"),
          .string("c"),
        ])
      ]),
      .map([
        "d": .map([
          "e": .string("f")
        ])
      ]),
    ],
    .object([
      "a": .list([
        .string("b"),
        .string("c"),
      ]),
      "d": .map([
        "e": .string("f")
      ]),
    ]),
    false
  ),
  Case(  // merge objects of various shapes
    [
      .object([
        "a": .list([
          .string("b")
        ])
      ]),
      .object([
        "d": .dynamic
      ]),
    ],
    .object([
      "a": .list([
        .string("b")
      ]),
      "d": .dynamic,
    ]),
    false
  ),
  Case(  // merge maps and objects
    [
      .map([
        "a": .list([
          .string("b")
        ])
      ]),
      .object([
        "d": .number(2)
      ]),
    ],
    .object([
      "a": .list([
        .string("b")
      ]),
      "d": .number(2),
    ]),
    false
  ),
  Case(  // attr a type and value is overridden
    [
      .object([
        "a": .list([
          .string("b")
        ]),
        "b": .string("b"),
      ]),
      .object([
        "a": .object([
          "e": .string("f")
        ])
      ]),
    ],
    .object([
      "a": .object([
        "e": .string("f")
      ]),
      "b": .string("b"),
    ]),
    false
  ),
  Case(  // argument error: non map type
    [
      .map([
        "a": .list([
          .string("b"),
          .string("c"),
        ])
      ]),
      .list([
        .string("d"),
        .string("e"),
      ]),
    ],
    nil,
    true
  ),
  Case(  // Empty maps are allowed in merge
    [
      .emptyMap(of: .string),
      .emptyMap(of: .string),
    ],
    .emptyMap(of: .string),
    false
  ),
  Case(  // Preserve marks from chosen elements
    [
      .map([
        "a": .string("a").marked("first"),
        "c": .string("c"),
        "d": .string("d").marked("first"),
      ]),
      .map([
        "a": .string("a"),
        "b": .string("b").marked("second"),
        "c": .string("c").marked("second"),
      ]),
    ],
    .map([
      "a": .string("a"),
      "b": .string("b").marked("second"),
      "c": .string("c").marked("second"),
      "d": .string("d").marked("first"),
    ]),
    false
  ),
  Case(  // Marks on the collections must be merged, even if empty
    [
      .map([
        "a": .string("a")
      ]).marked("first"),
      .map([
        "a": .string("a"),
        "b": .string("b"),
      ]).marked("second"),
      .emptyMap(of: .string).marked("third"),
    ],
    .map([
      "a": .string("a"),
      "b": .string("b"),
    ]).withMarks(CtyValueMarks("first", "second", "third")),
    false
  ),
  Case(  // Similar test but where all args are the same object type
    [
      .object([
        "a": .string("a"),
        "b": .null(.string),
      ]).marked("first"),
      .object([
        "a": .string("A"),
        "b": .string("B"),
      ]).marked("second"),
    ],
    .object([
      "a": .string("A"),
      "b": .string("B"),
    ]).withMarks(CtyValueMarks("first", "second")),
    false
  ),
]) { test in
  let a = test.argDescriptions
  return "TestMerge/merge(\(listSyntax(a)))"
}

@Test("TestMerge", arguments: mergeCases)
func merge(_ test: Named) {
  test.check { try CtyFunction.merge.call($0) }
}

private let indexCases = try! namedCases([
  Case(
    .list([.true]),
    .number(0),
    .true
  ),
  Case(
    .map(["hello": .true]),
    .string("hello"),
    .true
  ),
  Case(
    .tuple([.true, .string("hello")]),
    .number(0),
    .true
  ),
  Case(
    .tuple([.true, .string("hello")]),
    .number(1),
    .string("hello")
  ),
  Case(
    .emptyList(of: .number),
    .unknown(.number),
    .unknown(.number)
  ),
  Case(
    .unknown(.list(.bool)),
    .unknown(.number),
    .unknown(.bool)
  ),
  Case(
    .emptyList(of: .number),
    .dynamic,
    .unknown(.number)
  ),
  Case(
    .emptyMap(of: .number),
    .dynamic,
    .unknown(.number)
  ),
  Case(
    .dynamic,
    .string("hello"),
    .dynamic
  ),
  Case(
    .dynamic,
    .dynamic,
    .dynamic
  ),
]) { test in
  let a = test.argDescriptions
  return "TestIndex/Index(\(a[0]),\(a[1]))"
}

@Test("TestIndex", arguments: indexCases)
func index(_ test: Named) {
  test.check { try CtyFunction.index.call($0) }
}

private let lengthCases = try! namedCases([
  Case(
    .emptyList(of: .number),
    .number(0)
  ),
  Case(
    .list([.true]),
    .number(1)
  ),
  Case(
    .emptySet(of: .number),
    .number(0)
  ),
  Case(
    .set([.true]),
    .number(1)
  ),
  Case(
    .set([.true, .false]),
    .number(2)
  ),
  Case(
    .set([.true, .unknown(.bool)]),
    // Don't know if the unknown in the input represents .true or .false,
    // so it may or may not coalesce with the one known value.
    .unknown(.number).refined {
      $0.excludeNull()
      $0.limitNumber(from: .inclusive(.number(1)), to: .inclusive(.number(2)))
    }
  ),
  Case(
    .set([.unknown(.bool)]),
    .number(1)  // Will be one regardless of what value the unknown in the input is representing
  ),
  Case(
    .emptyMap(of: .bool),
    .number(0)
  ),
  Case(
    .map(["hello": .true]),
    .number(1)
  ),
  Case(
    .emptyTuple,
    .number(0)
  ),
  Case(
    .tuple([.true]),
    .number(1)
  ),
  Case(
    .unknown(.list(.bool)),
    .unknown(.number).refined {
      $0.excludeNull()
      $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.number(Int.max)))
    }
  ),
  Case(
    .dynamic,
    .unknown(.number).refined {
      $0.excludeNull()
      $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.number(Int.max)))
    }
  ),
  Case(
    .unknown(.list(.bool)).refined { $0.limitLength(to: ...2) },
    .unknown(.number).refined {
      $0.excludeNull()
      $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.number(2)))
    }
  ),
  Case(  // Marked collections return a marked length
    .list([
      .string("hello"),
      .string("world"),
    ]).marked("secret"),
    .number(2).marked("secret")
  ),
  Case(  // Marks on values in unmarked collections do not propagate
    .list([
      .string("hello").marked("a"),
      .string("world").marked("b"),
    ]),
    .number(2)
  ),
]) { test in
  let a = test.argDescriptions
  return "TestLength/Length(\(a[0]))"
}

@Test("TestLength", arguments: lengthCases)
func length(_ test: Named) {
  test.check { try CtyFunction.length.call($0) }
}

private let lookupCases = try! namedCases([
  Case(
    .emptyMap(of: .string),
    .string("baz"),
    .string("foo"),
    .string("foo")
  ),
  Case(
    .map([
      "foo": .string("bar")
    ]),
    .string("foo"),
    .string("nope"),
    .string("bar")
  ),
  Case(  // successful marked collection lookup returns marked value
    .map([
      "boop": .string("beep")
    ]).marked("a"),
    .string("boop"),
    .string("nope"),
    .string("beep").marked("a")
  ),
  Case(  // apply collection marks to unknown return vaue
    .map([
      "boop": .string("beep"),
      "frob": .unknown(.string),
    ]).marked("a"),
    .string("boop"),
    .string("nope"),
    .unknown(.string).marked("a")
  ),
  Case(  // propagate collection marks to default when returning
    .map([
      "boop": .string("beep")
    ]).marked("a"),
    .string("frob"),
    .string("nope").marked("b"),
    .string("nope").withMarks(CtyValueMarks("a", "b"))
  ),
  Case(  // on unmarked collection, return only marks from found value
    .map([
      "boop": .string("beep").marked("a"),
      "frob": .string("honk").marked("b"),
    ]),
    .string("frob"),
    .string("nope").marked("c"),
    .string("honk").marked("b")
  ),
  Case(  // on unmarked collection, return default exactly on missing
    .map([
      "boop": .string("beep").marked("a"),
      "frob": .string("honk").marked("b"),
    ]),
    .string("squish"),
    .string("nope").marked("c"),
    .string("nope").marked("c")
  ),
  Case(  // retain marks on default if converted
    .map([
      "boop": .string("beep").marked("a"),
      "frob": .string("honk").marked("b"),
    ]),
    .string("squish"),
    .number(5).marked("c"),
    .string("5").marked("c")
  ),
  Case(  // propagate marks from key
    .map([
      "boop": .string("beep"),
      "frob": .string("honk"),
    ]),
    .string("boop").marked("a"),
    .string("nope"),
    .string("beep").marked("a")
  ),
]) { test in
  let a = test.argDescriptions
  return "TestLookup/Lookup(\(a[0]),\(a[1]),\(a[2]))"
}

@Test("TestLookup", arguments: lookupCases)
func lookup(_ test: Named) {
  test.check { try CtyFunction.lookup.call($0) }
}

private let elementCases = try! namedCases([
  Case(
    listOfStrings,
    .number(2),
    .string("brown"),
    false
  ),
  Case(  // index greater than length(list)
    listOfStrings,
    .number(5),
    .string("quick"),
    false
  ),
  Case(  // negative index counts from the end of the list
    listOfStrings,
    .number(-1),
    .string("fox"),
    false
  ),
  Case(  // negative index can be out of bounds too
    listOfStrings,
    .number(-6),
    .string("brown"),
    false
  ),
  Case(  // minimum valid index
    listOfStrings,
    .number(-9_223_372_036_854_775_808),
    .string("the"),
    false
  ),
  Case(  // maximum valid index
    listOfStrings,
    .number(9_223_372_036_854_775_807),
    .string("fox"),
    false
  ),
  Case(  // list of lists
    .list([listOfStrings, listOfStrings]),
    .number(0),
    listOfStrings,
    false
  ),
  Case(
    listOfStrings,
    .unknown(.number),
    .unknown(.string),
    false
  ),
  Case(
    listOfInts,
    .number(2),
    .number(3),
    false
  ),
  Case(
    listWithUnknown,
    .number(2),
    .string("brown"),
    false
  ),
  Case(
    listWithUnknown,
    .number(3),
    .unknown(.string),
    false
  ),
  Case(  // preserve marks
    listWithMarks,
    .number(2),
    .string("brown").marked("fox"),
    false
  ),
  Case(  // marked items
    listWithMarks,
    .number(1),
    .string("quick"),
    false
  ),
  Case(  // The entire list is marked
    listWithMarks.marked("thewholeshebang"),
    .number(2),
    .string("brown").withMarks(CtyValueMarks("thewholeshebang", "fox")),
    false
  ),
  Case(
    listOfStrings,
    .string("brown"),  // definitely not an index
    .dynamic,
    true
  ),
  Case(
    listOfStrings,
    .number(0.5),
    .dynamic,
    true
  ),
  Case(  // index out of bounds of int64
    listOfStrings,
    mustParseNumber("-9223372036854775809"),
    .string("the"),
    true
  ),
  Case(  // index out of bounds of int64
    listOfStrings,
    mustParseNumber("9223372036854775808"),
    .string("fox"),
    true
  ),

  Case(
    tuple,
    .number(0),
    .string("the"),
    false
  ),
  Case(
    tuple,
    .number(1),
    .unknown(.string),
    false
  ),
  Case(
    tuple,
    .number(3),
    .false,
    false
  ),
  Case(
    tuple,
    .number(4),
    .string("the"),
    false
  ),
  Case(
    tuple,
    .number(10),
    .string("brown"),
    false
  ),
  Case(
    tuple,
    .number(-1),
    .false,
    false
  ),
  Case(
    tuple,
    .number(-6),
    .string("brown"),
    false
  ),

  Case(
    unknownTuple,
    .number(0),
    .unknown(.string),
    false
  ),
  Case(
    unknownTuple,
    .number(1),
    .unknown(.string),
    false
  ),
  Case(
    unknownTuple,
    .number(3),
    .unknown(.bool),
    false
  ),
  Case(
    unknownTuple,
    .number(4),
    .unknown(.string),
    false
  ),
  Case(
    unknownTuple,
    .number(10),
    .unknown(.string),
    false
  ),
  Case(
    unknownTuple,
    .number(-1),
    .unknown(.bool),
    false
  ),
  Case(
    unknownTuple,
    .number(-6),
    .unknown(.string),
    false
  ),
]) { test in
  let a = test.argDescriptions
  return "TestElement/Element(\(a[0]),\(a[1]))"
}

@Test("TestElement", arguments: elementCases)
func element(_ test: Named) {
  test.check { try CtyFunction.element.call($0) }
}

private let coalesceListCases = try! namedCases([
  Case(
    "returns first list if non-empty",
    [
      .list([
        .string("a"),
        .string("b"),
      ]),
      .list([
        .string("c"),
        .string("d"),
      ]),
    ],
    .list([
      .string("a"),
      .string("b"),
    ]),
    false
  ),
  Case(
    "returns second list if first is empty",
    [
      .emptyList(of: .string),
      .list([
        .string("c"),
        .string("d"),
      ]),
    ],
    .list([
      .string("c"),
      .string("d"),
    ]),
    false
  ),
  Case(
    "return type is dynamic, not unified",
    [
      .emptyList(of: .string),
      .list([
        .number(3),
        .number(4),
      ]),
    ],
    .list([
      .number(3),
      .number(4),
    ]),
    false
  ),
  Case(
    "works with tuples",
    [
      .emptyTuple,
      .tuple([
        .string("c"),
        .string("d"),
      ]),
    ],
    .tuple([
      .string("c"),
      .string("d"),
    ]),
    false
  ),
  Case(
    "unknown arguments",
    [
      .unknown(.list(.string)),
      .list([
        .string("c"),
        .string("d"),
      ]),
    ],
    .dynamic,
    false
  ),
  Case(
    "null arguments",
    [
      .null(.list(.string)),
      .list([
        .string("c"),
        .string("d"),
      ]),
    ],
    .list([
      .string("c"),
      .string("d"),
    ]),
    false
  ),
  Case(
    "all null arguments",
    [
      .null(.list(.string)),
      .null(.list(.string)),
    ],
    nil,
    true
  ),
  Case(
    "invalid arguments",
    [
      .map(["a": .true]),
      .object(["b": .false]),
    ],
    nil,
    true
  ),
  Case(
    "no arguments",
    [],
    nil,
    true
  ),
]) { test in
  return "TestCoalesceList/\(test.name!)"
}

@Test("TestCoalesceList", arguments: coalesceListCases)
func coalesceList(_ test: Named) {
  test.check { try CtyFunction.coalesceList.call($0) }
}

private let valuesCases = try! namedCases([
  Case(
    .emptyMap(of: .string),
    .emptyList(of: .string),
    ""
  ),
  Case(
    .emptyMap(of: .string).marked("a"),
    .emptyList(of: .string).marked("a"),
    ""
  ),
  Case(
    .null(.map(.string)),
    nil,
    "argument must not be null"
  ),
  Case(
    .unknown(.map(.string)),
    .unknown(.list(.string)).refinedAsNotNull(),
    ""
  ),
  Case(
    .map(["hello": .string("world")]),
    .list([.string("world")]),
    ""
  ),
  Case(  // The map itself is not marked, just an inner element.
    .map(["hello": .string("world").marked("a")]),
    .list([.string("world").marked("a")]),
    ""
  ),
  Case(  // The entire map is marked, so the resulting list is also marked.
    .map(["hello": .string("world")]).marked("a"),
    .list([.string("world")]).marked("a"),
    ""
  ),
  Case(  // Marked both inside and outside.
    .map(["hello": .string("world").marked("a")]).marked("a"),
    .list([.string("world").marked("a")]).marked("a"),
    ""
  ),
  Case(
    .object(["hello": .string("world")]),
    .tuple([.string("world")]),
    ""
  ),
  Case(
    .emptyObject,
    .emptyTuple,
    ""
  ),
  Case(
    .emptyObject.marked("a"),
    .emptyTuple.marked("a"),
    ""
  ),
  Case(
    .null(.emptyObject),
    nil,
    "argument must not be null"
  ),
  Case(
    .unknown(.emptyObject),
    .unknown(.emptyTuple).refinedAsNotNull(),
    ""
  ),
  Case(
    .unknown(.object(["a": .string])),
    .unknown(.tuple([.string])).refinedAsNotNull(),
    ""
  ),
  Case(  // The object itself is not marked, just an inner attribute value.
    .object(["hello": .string("world").marked("a")]),
    .tuple([.string("world").marked("a")]),
    ""
  ),
  Case(  // The entire object is marked, so the resulting tuple is also marked.
    .object(["hello": .string("world")]).marked("a"),
    .tuple([.string("world")]).marked("a"),
    ""
  ),
  Case(  // Marked both inside and outside.
    .object(["hello": .string("world").marked("a")]).marked("a"),
    .tuple([.string("world").marked("a")]).marked("a"),
    ""
  ),
]) { test in
  let a = test.argDescriptions
  return "TestValues/Values(\(a[0]))"
}

@Test("TestValues", arguments: valuesCases)
func values(_ test: Named) {
  test.check { try CtyFunction.values.call($0) }
}

private let zipmapCases = try! namedCases([
  // Lists of values (map result)
  Case(
    .emptyList(of: .string),
    .emptyList(of: .string),
    .emptyMap(of: .string),
    ""
  ),
  Case(
    .list([.string("bleep")]),
    .list([.string("bloop")]),
    .map([
      "bleep": .string("bloop")
    ]),
    ""
  ),
  Case(
    .list([.string("bleep"), .string("beep")]),
    .list([.string("bloop"), .string("boop")]),
    .map([
      "beep": .string("boop"),
      "bleep": .string("bloop"),
    ]),
    ""
  ),
  Case(
    .unknown(.list(.string)),
    .unknown(.list(.string)),
    .unknown(.map(.string)).refinedAsNotNull(),
    ""
  ),
  Case(
    .unknown(.list(.string)),
    .emptyList(of: .string),
    .unknown(.map(.string)).refinedAsNotNull(),
    ""
  ),
  Case(
    .emptyList(of: .string),
    .unknown(.list(.string)),
    .unknown(.map(.string)).refinedAsNotNull(),
    ""
  ),
  Case(
    .list([.string("bleep")]).marked("a"),
    .list([.string("bloop")]),
    .map([
      "bleep": .string("bloop")
    ]).marked("a"),
    ""
  ),
  Case(
    .list([.string("bleep")]),
    .list([.string("bloop")]).marked("b"),
    .map([
      "bleep": .string("bloop")
    ]).marked("b"),
    ""
  ),
  Case(
    .list([.string("bleep")]).marked("a"),
    .list([.string("bloop")]).marked("b"),
    .map([
      "bleep": .string("bloop")
    ]).marked("a").marked("b"),
    ""
  ),
  Case(
    // cty map keys don't have individual marks, so marks on elements
    // in the keys list aggregate with the resulting map as a whole.
    .list([.string("bleep").marked("a")]),
    .list([.string("bloop")]),
    .map([
      "bleep": .string("bloop")
    ]).marked("a"),
    ""
  ),
  Case(
    // cty map _values_ can have individual marks, so individual
    // elements in the values list should have their marks preserved.
    .list([.string("bleep")]),
    .list([.string("bloop").marked("a")]),
    .map([
      "bleep": .string("bloop").marked("a")
    ]),
    ""
  ),
  Case(
    .list([.string("boop")]),
    .emptyList(of: .string),
    nil,
    "number of keys (1) does not match number of values (0)"
  ),
  Case(
    .emptyList(of: .string),
    .list([.string("boop")]),
    nil,
    "number of keys (0) does not match number of values (1)"
  ),

  // Tuple of values (object result)
  Case(
    .emptyList(of: .string),
    .emptyTuple,
    .emptyObject,
    ""
  ),
  Case(
    .list([.string("bleep")]),
    .tuple([.string("bloop")]),
    .object([
      "bleep": .string("bloop")
    ]),
    ""
  ),
  Case(
    .list([.string("bleep"), .string("beep")]),
    .tuple([.string("bloop"), .string("boop")]),
    .object([
      "beep": .string("boop"),
      "bleep": .string("bloop"),
    ]),
    ""
  ),
  Case(
    .unknown(.list(.string)),
    .unknown(.emptyTuple),
    .dynamic,
    ""
  ),
  Case(
    .unknown(.list(.string)),
    .emptyTuple,
    .dynamic,
    ""
  ),
  Case(
    .emptyList(of: .string),
    .unknown(.emptyTuple),
    .unknown(.emptyObject).refinedAsNotNull(),
    ""
  ),
  Case(
    .list([.string("bleep")]).marked("a"),
    .tuple([.string("bloop")]),
    .object([
      "bleep": .string("bloop")
    ]).marked("a"),
    ""
  ),
  Case(
    .list([.string("bleep")]),
    .tuple([.string("bloop")]).marked("b"),
    .object([
      "bleep": .string("bloop")
    ]).marked("b"),
    ""
  ),
  Case(
    .list([.string("bleep")]).marked("a"),
    .tuple([.string("bloop")]).marked("b"),
    .object([
      "bleep": .string("bloop")
    ]).marked("a").marked("b"),
    ""
  ),
  Case(
    // cty object attributes don't have individual marks, so marks on
    // elements in the keys list aggregate with the resulting object as
    // a whole.
    .list([.string("bleep").marked("a")]),
    .tuple([.string("bloop")]),
    .object([
      "bleep": .string("bloop")
    ]).marked("a"),
    ""
  ),
  Case(
    // cty attribute _values_ can have individual marks, so individual
    // elements in the values list should have their marks preserved.
    .list([.string("bleep")]),
    .tuple([.string("bloop").marked("a")]),
    .object([
      "bleep": .string("bloop").marked("a")
    ]),
    ""
  ),
  Case(
    .list([.string("boop")]),
    .emptyTuple,
    nil,
    "number of keys (1) does not match number of values (0)"
  ),
  Case(
    .emptyList(of: .string),
    .tuple([.string("boop")]),
    nil,
    "number of keys (0) does not match number of values (1)"
  ),
]) { test in
  let a = test.argDescriptions
  return "TestZipMap/ZipMap(\(a[0]), \(a[1]))"
}

@Test("TestZipMap", arguments: zipmapCases)
func zipmap(_ test: Named) {
  test.check { try CtyFunction.zipMap.call($0) }
}

private let keysCases = try! namedCases([
  Case(
    .emptyMap(of: .string),
    .emptyList(of: .string),
    ""
  ),
  Case(
    .emptyMap(of: .string).marked("a"),
    .emptyList(of: .string).marked("a"),
    ""
  ),
  Case(
    .null(.map(.string)),
    nil,
    "argument must not be null"
  ),
  Case(
    .map(["hello": .string("world")]),
    .list([.string("hello")]),
    ""
  ),
  Case(  // The map itself is not marked, just an inner element.
    .map(["hello": .string("world").marked("a")]),
    .list([.string("hello")]),
    ""
  ),
  Case(  // The entire map is marked, so the resulting list is also marked.
    .map(["hello": .string("world")]).marked("a"),
    .list([.string("hello")]).marked("a"),
    ""
  ),
  Case(  // Marked both inside and outside.
    .map(["hello": .string("world").marked("a")]).marked("a"),
    .list([.string("hello")]).marked("a"),
    ""
  ),
  Case(
    .object(["hello": .string("world")]),
    .tuple([.string("hello")]),
    ""
  ),
  Case(
    .emptyObject,
    .emptyTuple,
    ""
  ),
  Case(
    .emptyObject.marked("a"),
    .emptyTuple.marked("a"),
    ""
  ),
  Case(
    .null(.emptyObject),
    nil,
    "argument must not be null"
  ),
  Case(
    .unknown(.emptyObject),
    .emptyTuple,
    ""
  ),
  Case(
    .unknown(.object(["a": .string])),
    .tuple([.string("a")]),
    ""
  ),
  Case(  // The object itself is not marked, just an inner attribute value.
    .object(["hello": .string("world").marked("a")]),
    .tuple([.string("hello")]),
    ""
  ),
  Case(  // The entire object is marked, so the resulting tuple is also marked.
    .object(["hello": .string("world")]).marked("a"),
    .tuple([.string("hello")]).marked("a"),
    ""
  ),
  Case(  // Marked both inside and outside.
    .object(["hello": .string("world").marked("a")]).marked("a"),
    .tuple([.string("hello")]).marked("a"),
    ""
  ),
]) { test in
  let a = test.argDescriptions
  return "TestKeys/Keys(\(a[0]))"
}

@Test("TestKeys", arguments: keysCases)
func keys(_ test: Named) {
  test.check { try CtyFunction.keys.call($0) }
}

private let flattenCases = try! namedCases([
  Case(  // An empty list
    .emptyList(of: .string),
    .emptyTuple,
    ""
  ),
  Case(  // Lists can contain unknown values
    .list([
      .list([
        .unknown(.string),
        .string("a"),
      ]),
      .list([
        .unknown(.string),
        .string("b"),
        .unknown(.string),
      ]),
    ]),
    .tuple([
      .unknown(.string),
      .string("a"),
      .unknown(.string),
      .string("b"),
      .unknown(.string),
    ]),
    ""
  ),
  Case(  // An unknown list gives an unknown value of unknown type
    .unknown(.list(.list(.string))),
    .unknown(.dynamic),
    ""
  ),
  Case(  // Type error
    .emptyMap(of: .string),
    .dynamic,
    "can only flatten lists, sets and tuples"
  ),
  Case(  // Top-level list marks should carry over
    .list([
      .list([
        .string("a")
      ]),
      .list([
        .string("b"),
        .string("c"),
      ]),
      .emptyList(of: .string),
    ]).marked("mark"),
    .tuple([
      .string("a"),
      .string("b"),
      .string("c"),
    ]).marked("mark"),
    ""
  ),
  Case(  // Inner list marks should apply to the result collection
    .list([
      .list([
        .string("a")
      ]).marked("first"),
      .list([
        .string("b"),
        .string("c"),
      ]).marked("second"),
      .emptyList(of: .string).marked("third"),
    ]),
    .tuple([
      .string("a"),
      .string("b"),
      .string("c"),
    ]).withMarks(CtyValueMarks("first", "second", "third")),
    ""
  ),
  Case(  // Non-list element marks should be retained on the element only
    .list([
      .list([
        .string("a").marked("a")
      ]),
      .list([
        .string("b").marked("b"),
        .string("c").marked("b"),
      ]),
    ]),
    .tuple([
      .string("a").marked("a"),
      .string("b").marked("b"),
      .string("c").marked("b"),
    ]),
    ""
  ),
  Case(  // Nested unknown lists/sets/tuples should still propagate marks
    .list([
      .list([.string("a")]).marked("first"),
      .unknown(.list(.string)).marked("second"),
      .list([.string("c")]).marked("third"),
    ]),
    .unknown(.dynamic).withMarks(CtyValueMarks("first", "second", "third")),
    ""
  ),
  Case(  // Empty marked list retains marks
    .emptyList(of: .string).marked("a"),
    .emptyTuple.marked("a"),
    ""
  ),
  Case(
    .emptyList(of: .number),
    .emptyTuple,
    ""
  ),
  Case(
    .list([
      .dynamic
    ]),
    .dynamic,
    ""
  ),
  Case(
    .tuple([
      .list([
        .list([
          .dynamic
        ])
      ]),
      .list([
        .list([
          .dynamic
        ]).marked("marked")
      ]),
    ]),
    .dynamic.marked("marked"),
    ""
  ),
  Case(
    .tuple([
      .list([
        .object([
          "blop": .list([
            .dynamic
          ])
        ])
      ]),
      .list([
        .object([
          "bloop": .dynamic
        ])
      ]),
    ]),
    .tuple([
      .object([
        "blop": .list([
          .dynamic
        ])
      ]),
      .object([
        "bloop": .dynamic
      ]),
    ]),
    ""
  ),
  Case(
    .list([
      .list([
        .object([
          "bloop": .dynamic
        ])
      ]),
      .list([
        .object([
          "bloop": .dynamic
        ])
      ]),
    ]),
    .tuple([
      .object([
        "bloop": .dynamic
      ]),
      .object([
        "bloop": .dynamic
      ]),
    ]),
    ""
  ),
  Case(
    .tuple([
      .string("a"),
      .list([
        .string("b")
      ]),
      .tuple([
        .list([
          .string("c")
        ]),
        .list([
          .string("d"),
          .string("e"),
        ]),
      ]),
    ]),
    .tuple([
      .string("a"),
      .string("b"),
      .string("c"),
      .string("d"),
      .string("e"),
    ]),
    ""
  ),
  Case(
    .tuple([
      .tuple([
        .string("a"),
        .string("b"),
      ]),
      .null(.dynamic),
      .tuple([
        .string("c")
      ]),
    ]),
    .tuple([
      .string("a"),
      .string("b"),
      .null(.dynamic),
      .string("c"),
    ]),
    ""
  ),
  Case(
    .tuple([
      .tuple([
        .string("a"),
        .string("b"),
      ]),
      .dynamic,
      .tuple([
        .string("c")
      ]),
    ]),
    .unknown(.dynamic),
    ""
  ),
  Case(
    // null of an unknown type
    .tuple([
      .null(.dynamic),
      .true,
    ]),
    .tuple([
      .null(.dynamic),
      .true,
    ]),
    ""
  ),
  Case(
    // null of a string type
    .tuple([
      .null(.string),
      .true,
    ]),
    .tuple([
      .null(.string),
      .true,
    ]),
    ""
  ),
  Case(
    // null of a list type
    .tuple([
      .null(.list(.string)),
      .true,
    ]),
    .tuple([
      .null(.list(.string)),
      .true,
    ]),
    ""
  ),
  Case(
    // null of a tuple type
    .tuple([
      .null(.emptyTuple),
      .true,
    ]),
    .tuple([
      .null(.emptyTuple),
      .true,
    ]),
    ""
  ),
  Case(
    // nested null of an unknown type
    .tuple([
      .tuple([
        .null(.dynamic)
      ]),
      .true,
    ]),
    .tuple([
      .null(.dynamic),
      .true,
    ]),
    ""
  ),
  Case(
    // nested null of a string type
    .tuple([
      .tuple([
        .null(.string)
      ]),
      .true,
    ]),
    .tuple([
      .null(.string),
      .true,
    ]),
    ""
  ),
  Case(
    // nested null of a list type
    .tuple([
      .tuple([
        .null(.list(.string))
      ]),
      .true,
    ]),
    .tuple([
      .null(.list(.string)),
      .true,
    ]),
    ""
  ),
  Case(
    // nested null of a tuple type
    .tuple([
      .tuple([
        .null(.emptyTuple)
      ]),
      .true,
    ]),
    .tuple([
      .null(.emptyTuple),
      .true,
    ]),
    ""
  ),
]) { test in
  let a = test.argDescriptions
  return "TestFlatten/Flatten(\(a[0]))"
}

@Test("TestFlatten", arguments: flattenCases)
func flatten(_ test: Named) {
  test.check { try CtyFunction.flatten.call($0) }
}

private let setProductCases = try! namedCases([
  Case(
    [.emptyList(of: .string)],
    nil,
    "at least two arguments are required"
  ),
  Case(
    [
      .emptyList(of: .emptyObject),
      .list([
        .string("quick"),
        .string("fox"),
      ]),
    ],
    .emptyList(of: .tuple([.emptyObject, .string])),
    ""
  ),
  Case(
    [
      .emptySet(of: .emptyObject),
      .set([
        .string("quick"),
        .string("fox"),
      ]),
    ],
    .emptySet(of: .tuple([.emptyObject, .string])),
    ""
  ),
  Case(
    [
      .emptyList(of: .emptyObject),
      .emptyList(of: .emptyObject),
    ],
    .emptyList(of: .tuple([.emptyObject, .emptyObject])),
    ""
  ),
  Case(
    [
      .emptySet(of: .emptyObject),
      .emptySet(of: .emptyObject),
    ],
    .emptySet(of: .tuple([.emptyObject, .emptyObject])),
    ""
  ),
  Case(
    [
      .list([.emptyList(of: .string)]),
      .list([.emptyList(of: .string)]),
    ],
    .list([.tuple([.emptyList(of: .string), .emptyList(of: .string)])]),
    ""
  ),
  Case(
    [
      .set([.emptyList(of: .string)]),
      .set([.emptyList(of: .string)]),
    ],
    .set([.tuple([.emptyList(of: .string), .emptyList(of: .string)])]),
    ""
  ),
  Case(
    [
      .set([.emptyList(of: .string).marked("a")]),
      .set([.emptyList(of: .string)]),
    ],
    .set([.tuple([.emptyList(of: .string).marked("a"), .emptyList(of: .string)])]),
    ""
  ),
  Case(
    [
      .tuple([
        .string("the"),
        .string("brown"),
      ]),
      .tuple([
        .string("fox"),
        .number(3),
      ]),
    ],
    .list([
      .tuple([.string("the"), .string("fox")]),
      .tuple([.string("the"), .string("3")]),
      .tuple([.string("brown"), .string("fox")]),
      .tuple([.string("brown"), .string("3")]),
    ]),
    ""
  ),
  Case(
    [
      .set([
        .string("the"),
        .string("brown"),
      ]),
      .set([
        .string("quick"),
        .string("fox"),
      ]),
    ],
    .set([
      .tuple([.string("the"), .string("quick")]),
      .tuple([.string("the"), .string("fox")]),
      .tuple([.string("brown"), .string("quick")]),
      .tuple([.string("brown"), .string("fox")]),
    ]),
    ""
  ),
  Case(  // The collection itself is not marked, just some elements
    [
      .set([
        .string("the"),
        .string("brown").marked("a"),
      ]),
      .set([
        .string("quick"),
        .string("fox").marked("b"),
      ]),
    ],
    // Sets don't allow individually-marked elements, so the marks
    // end up aggregating on the set itself anyway in this case.
    .set([
      .tuple([.string("the"), .string("quick")]),
      .tuple([.string("the"), .string("fox")]),
      .tuple([.string("brown"), .string("quick")]),
      .tuple([.string("brown"), .string("fox")]),
    ]).marked("a").marked("b"),
    ""
  ),
  Case(  // The collections are marked
    [
      .set([
        .string("the"),
        .string("brown"),
      ]).marked("a"),
      .set([
        .string("quick"),
        .string("fox"),
      ]).marked("b"),
    ],
    .set([
      .tuple([.string("the"), .string("quick")]),
      .tuple([.string("the"), .string("fox")]),
      .tuple([.string("brown"), .string("quick")]),
      .tuple([.string("brown"), .string("fox")]),
    ]).marked("a").marked("b"),
    ""
  ),
  Case(  // One collection is marked
    [
      .set([
        .string("the"),
        .string("brown"),
      ]).marked("a"),
      .set([
        .string("quick"),
        .string("fox"),
      ]),
    ],
    .set([
      .tuple([.string("the"), .string("quick")]),
      .tuple([.string("the"), .string("fox")]),
      .tuple([.string("brown"), .string("quick")]),
      .tuple([.string("brown"), .string("fox")]),
    ]).marked("a"),
    ""
  ),
  Case(  // Inner and outer marks
    [
      .set([
        .string("the"),
        .string("brown").marked("a"),
      ]).marked("b"),
      .set([
        .string("quick"),
        .string("fox").marked("c"),
      ]),
    ],
    .set([
      .tuple([.string("the"), .string("quick")]),
      .tuple([.string("the"), .string("fox")]),
      .tuple([.string("brown"), .string("quick")]),
      .tuple([.string("brown"), .string("fox")]),
    ]).withMarks(CtyValueMarks("b", "c", "a")),
    ""
  ),

  // SetproductFunc supports lists too, in which case it preserves the
  // input order and returns a list as the result. In this case we can
  // preserve the marks more precisely.
  Case(  // The collection itself is not marked, just some elements
    [
      .list([
        .string("the"),
        .string("brown").marked("a"),
      ]),
      .list([
        .string("quick"),
        .string("fox").marked("b"),
      ]),
    ],
    .list([
      .tuple([.string("the"), .string("quick")]),
      .tuple([.string("the"), .string("fox").marked("b")]),
      .tuple([.string("brown").marked("a"), .string("quick")]),
      .tuple([.string("brown").marked("a"), .string("fox").marked("b")]),
    ]),
    ""
  ),
  Case(  // The collections are marked
    [
      .list([
        .string("the"),
        .string("brown"),
      ]).marked("a"),
      .list([
        .string("quick"),
        .string("fox"),
      ]).marked("b"),
    ],
    .list([
      .tuple([.string("the"), .string("quick")]),
      .tuple([.string("the"), .string("fox")]),
      .tuple([.string("brown"), .string("quick")]),
      .tuple([.string("brown"), .string("fox")]),
    ]).marked("a").marked("b"),
    ""
  ),
  Case(  // One collection is marked
    [
      .list([
        .string("the"),
        .string("brown"),
      ]).marked("a"),
      .list([
        .string("quick"),
        .string("fox"),
      ]),
    ],
    .list([
      .tuple([.string("the"), .string("quick")]),
      .tuple([.string("the"), .string("fox")]),
      .tuple([.string("brown"), .string("quick")]),
      .tuple([.string("brown"), .string("fox")]),
    ]).marked("a"),
    ""
  ),
  Case(  // Inner and outer marks
    [
      .list([
        .string("the"),
        .string("brown").marked("a"),
      ]).marked("b"),
      .list([
        .string("quick"),
        .string("fox").marked("c"),
      ]),
    ],
    .list([
      .tuple([.string("the"), .string("quick")]),
      .tuple([.string("the"), .string("fox").marked("c")]),
      .tuple([.string("brown").marked("a"), .string("quick")]),
      .tuple([.string("brown").marked("a"), .string("fox").marked("c")]),
    ]).marked("b"),
    ""
  ),
  Case(
    // Empty lists with marks should propagate the marks
    [
      .emptyList(of: .string).marked("a"),
      .emptyList(of: .bool).marked("b"),
    ],
    .emptyList(of: .tuple([.string, .bool])).withMarks(CtyValueMarks("a", "b")),
    ""
  ),
  Case(
    // Empty sets with marks should propagate the marks
    [
      .emptySet(of: .string).marked("a"),
      .emptySet(of: .bool).marked("b"),
    ],
    .emptySet(of: .tuple([.string, .bool])).withMarks(CtyValueMarks("a", "b")),
    ""
  ),
  Case(
    // Arguments which are sets with partially unknown values results
    // in unknown length (since the unknown values may already be
    // present in the set). This gives an unknown result preserving all
    // marks
    [
      .set([.string("x"), .unknown(.string)]).marked("a"),
      .set([.true, .false]).marked("b"),
    ],
    .unknown(.set(.tuple([.string, .bool]))).refinedAsNotNull().withMarks(CtyValueMarks("a", "b")),
    ""
  ),
  Case(
    [
      .set([.true]),
      .dynamic,
    ],
    .dynamic,
    ""
  ),

  // If the inputs have unknown lengths but have length refinements then
  // we can potentially refine our unknown result too.
  Case(
    [
      .unknown(.set(.string)).refined { $0.limitLength(to: ...2) },
      .unknown(.set(.number)).refined { $0.limitLength(to: ...3) },
    ],
    // Each input can be empty, so the result can be too.
    .unknown(.set(.tuple([.string, .number]))).refined {
      $0.excludeNull()
      $0.limitLength(to: ...6)
    },
    ""
  ),
  Case(
    [
      .unknown(.set(.string)).refined { $0.limitLength(to: 1...2) },
      .unknown(.set(.number)).refined { $0.limitLength(to: 1...3) },
    ],
    .unknown(.set(.tuple([.string, .number]))).refined {
      $0.excludeNull()
      $0.limitLength(to: 1...)
      $0.limitLength(to: ...6)
    },
    ""
  ),
  Case(
    [
      .unknown(.set(.string)).refined { $0.limitLength(to: ...2) },
      .emptySet(of: .number),
    ],
    .emptySet(of: .tuple([.string, .number])),  // deduced from refinements
    ""
  ),
  Case(
    // If we have any input with a very large maximum element count then we'll
    // just leave the result length unrefined to reduce the risk of integer overflow.
    [
      .unknown(.set(.string)).refined { $0.limitLength(to: ...2) },
      .unknown(.set(.number)).refined { $0.limitLength(to: ...4096) },
    ],
    .unknown(.set(.tuple([.string, .number]))).refinedAsNotNull(),
    ""
  ),
  Case(
    [
      .unknown(.list(.string)).refined { $0.limitLength(to: ...2) },
      .unknown(.list(.number)).refined { $0.limitLength(to: ...3) },
    ],
    .unknown(.list(.tuple([.string, .number]))).refined {
      $0.excludeNull()
      $0.limitLength(to: ...6)
    },
    ""
  ),
  Case(
    [
      .unknown(.list(.string)).refined { $0.limitLength(to: ...2) },
      .emptyList(of: .number),
    ],
    .emptyList(of: .tuple([.string, .number])),  // deduced from refinements
    ""
  ),
  Case(
    [
      .unknown(.tuple([.string, .string])),
      .unknown(.tuple([.number, .number, .number])),
    ],
    // A list result does not coalesce, so its lower bound could be higher,
    // but the refinement is the one for a set.
    .unknown(.list(.tuple([.string, .number]))).refined {
      $0.excludeNull()
      $0.limitLength(to: 1...)
      $0.limitLength(to: ...6)
    },
    ""
  ),
  Case(
    [
      .unknown(.tuple([.string, .string])),
      .emptyTuple,
    ],
    .emptyList(of: .tuple([.string, .dynamic])),
    ""
  ),
]) { test in
  let a = test.argDescriptions
  return "TestSetproduct/Setproduct(\(listSyntax(a)))"
}

@Test("TestSetproduct", arguments: setProductCases)
func setProduct(_ test: Named) {
  test.check { try CtyFunction.setProduct.call($0) }
}

private let reverseListCases = try! namedCases([
  Case(
    nil,
    nil,
    "argument must not be null"
  ),
  Case(
    .emptyList(of: .string),
    .emptyList(of: .string),
    ""
  ),
  Case(
    .emptyList(of: .string).marked("foo"),
    .emptyList(of: .string).marked("foo"),
    ""
  ),
  Case(
    .unknown(.list(.string)),
    .unknown(.list(.string)).refinedAsNotNull(),
    ""
  ),
  Case(
    // go-cty returns the unknown result before the implementation can
    // move the mark.
    .unknown(.list(.string)).marked("outer"),
    .unknown(.list(.string)).refinedAsNotNull(),
    ""
  ),
  Case(  // marks on list elements
    .list([
      .string("beep").marked("boop"),
      .string("bop"),
      .string("bloop"),
    ]),
    .list([
      .string("bloop"),
      .string("bop"),
      .string("beep").marked("boop"),
    ]),
    ""
  ),
  Case(  // marks on the entire input are preserved
    .list([
      .string("beep").marked("boop"),
      .string("bop"),
      .string("bloop"),
    ]).marked("outer"),
    .list([
      .string("bloop"),
      .string("bop"),
      .string("beep").marked("boop"),
    ]).marked("outer"),
    ""
  ),
  Case(  // marks on tuple elements
    .tuple([
      .string("beep").marked("boop"),
      .string("bop"),
      .string("bloop"),
    ]),
    .tuple([
      .string("bloop"),
      .string("bop"),
      .string("beep").marked("boop"),
    ]),
    ""
  ),
  // Set elements don't support individual marks; any marks on elements get
  // propegated to the entire set.
  Case(
    .set([
      .string("beep").marked("boop"),
      .string("bop"),
      .string("bloop"),
    ]),
    // sets end up sorted alphabetically when converted to lists
    .list([
      .string("bop"),
      .string("bloop"),
      .string("beep"),
    ]).marked("boop"),
    ""
  ),
]) { test in
  let a = test.argDescriptions
  return "TestReverseList/ReverseList(\(a[0]))"
}

@Test("TestReverseList", arguments: reverseListCases)
func reverseList(_ test: Named) {
  test.check { try CtyFunction.reverseList.call($0) }
}

private let sliceCases = try! namedCases([
  Case(
    input: .list([
      .string("a"),
      .string("b"),
      .string("c"),
    ]),
    start: .number(0),
    end: .number(2),
    want: .list([
      .string("a"),
      .string("b"),
    ]),
    err: ""
  ),
  Case(  // The entire input list is marked, so the return should be marked
    input: .list([
      .string("a"),
      .string("b"),
      .string("c"),
    ]).marked("bloop"),
    start: .number(0),
    end: .number(2),
    want: .list([
      .string("a"),
      .string("b"),
    ]).marked("bloop"),
    err: ""
  ),
  Case(  // individual element marks should be preserved
    input: .list([
      .string("a"),
      .string("b").marked("bloop"),
      .string("c"),
    ]),
    start: .number(0),
    end: .number(2),
    want: .list([
      .string("a"),
      .string("b").marked("bloop"),
    ]),
    err: ""
  ),
]) { test in
  let a = test.argDescriptions
  return "TestSlice/Slice(\(a[0]))"
}

@Test("TestSlice", arguments: sliceCases)
func slice(_ test: Named) {
  test.check { try CtyFunction.slice.call($0) }
}

private let distinctCases = try! namedCases([
  // Empty list (string type)
  Case(
    .emptyList(of: .string),
    .emptyList(of: .string),
    ""
  ),
  // Empty list (number type)
  Case(
    .emptyList(of: .number),
    .emptyList(of: .number),
    ""
  ),
  // Empty list (unknown element type)
  Case(
    .emptyList(of: .dynamic),
    .emptyList(of: .dynamic),
    ""
  ),
  // List with single element
  Case(
    .list([
      .string("single")
    ]),
    .list([
      .string("single")
    ]),
    ""
  ),
  // List where all elements are identical
  Case(
    .list([
      .number(42),
      .number(42),
      .number(42),
    ]),
    .list([
      .number(42)
    ]),
    ""
  ),
  // List that is already distinct
  Case(
    .list([
      .string("a"),
      .string("b"),
      .string("c"),
    ]),
    .list([
      .string("a"),
      .string("b"),
      .string("c"),
    ]),
    ""
  ),
  // List with nested lists
  Case(
    .list([
      .list([
        .string("a"),
        .string("a"),
      ]),
      .list([
        .string("b")
      ]),
      .list([
        .string("a"),
        .string("a"),
      ]),
    ]),
    .list([
      .list([
        .string("a"),
        .string("a"),
      ]),
      .list([
        .string("b")
      ]),
    ]),
    ""
  ),
  // Wholly-unknown list
  Case(
    .unknown(.list(.string)),
    .unknown(.list(.string)).refinedAsNotNull(),
    ""
  ),
  // List with unknown values
  Case(
    .list([
      .unknown(.string),
      .string("a"),
      .string("b"),
      .unknown(.string),
    ]),
    .unknown(.list(.string)).refinedAsNotNull(),
    ""
  ),
  // null list
  Case(
    .null(.list(.string)),
    nil,
    "argument must not be null"
  ),
  // List with null values
  Case(
    .list([
      .null(.string),
      .string("a"),
      .null(.string),
      .string("b"),
    ]),
    .list([
      .null(.string),
      .string("a"),
      .string("b"),
    ]),
    ""
  ),
]) { test in
  let a = test.argDescriptions
  return "TestDistinct/Distinct(\(a[0]))"
}

@Test("TestDistinct", arguments: distinctCases)
func distinct(_ test: Named) {
  test.check { try CtyFunction.distinct.call($0) }
}
