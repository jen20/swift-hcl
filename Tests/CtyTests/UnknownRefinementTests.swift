import Cty
import Testing

@Suite struct UnknownRefinementTests {
  enum Want: Sendable {
    case value(CtyValue)
    /// The operation stops the program, so an exit test checks that the
    /// process stops with the message.
    case panic(String)
  }

  struct Case: Sendable, CustomTestStringConvertible {
    let name: String
    let build: @Sendable () -> CtyValue
    let want: Want

    var testDescription: String { name }
  }

  static let valueRefineCases: [Case] =
    try! [
      Case(
        name: "DynamicVal silently ignores all refinements",
        // This value, unlike any other, accepts every refinement, ignores
        // it, and stays itself. Existing code expects cty.DynamicVal to be
        // the only unknown value of an unknown type, apart from marks.
        build: {
          CtyValue.dynamic.refined {
            $0.excludeNull()
            $0.requirePrefix("beep")
            $0.limitNumber(from: .inclusive(.zero), to: .inclusive(.number(10)))
            $0.limitLength(to: 5)
          }
        },
        want: .value(.dynamic)
      ),
      Case(
        name: "untyped null can be refined as being null",
        build: { CtyValue.null(.dynamic).refined { $0.requireNull() } },
        want: .value(.null(.dynamic))
      ),
      Case(
        name: "untyped null cannot be refined as being non-null",
        build: { CtyValue.null(.dynamic).refinedAsNotNull() },
        want: .panic("refining null value as non-null")
      ),
      Case(
        name: "unknown object can be refined non-null",
        build: { CtyValue.unknown(.emptyObject).refinedAsNotNull() },
        want: .value(CtyValue.unknown(.emptyObject).refinedAsNotNull())
      ),
      Case(
        name: "unknown tuple can be refined non-null",
        build: { CtyValue.unknown(.emptyTuple).refinedAsNotNull() },
        want: .value(CtyValue.unknown(.emptyTuple).refinedAsNotNull())
      ),
      Case(
        name: "unknown list can be refined non-null",
        build: { CtyValue.unknown(.list(.string)).refinedAsNotNull() },
        want: .value(CtyValue.unknown(.list(.string)).refinedAsNotNull())
      ),
      Case(
        name: "unknown map can be refined non-null",
        build: { CtyValue.unknown(.map(.string)).refinedAsNotNull() },
        want: .value(CtyValue.unknown(.map(.string)).refinedAsNotNull())
      ),
      Case(
        name: "unknown set can be refined non-null",
        build: { CtyValue.unknown(.set(.string)).refinedAsNotNull() },
        want: .value(CtyValue.unknown(.set(.string)).refinedAsNotNull())
      ),
      Case(
        name: "unknown string can be refined non-null",
        build: { CtyValue.unknown(.string).refinedAsNotNull() },
        want: .value(CtyValue.unknown(.string).refinedAsNotNull())
      ),
      Case(
        name: "unknown number can be refined non-null",
        build: { CtyValue.unknown(.number).refinedAsNotNull() },
        want: .value(CtyValue.unknown(.number).refinedAsNotNull())
      ),
      Case(
        name: "unknown bool can be refined non-null",
        build: { CtyValue.unknown(.bool).refinedAsNotNull() },
        want: .value(CtyValue.unknown(.bool).refinedAsNotNull())
      ),
      Case(
        name: "known null value can have its nullness confirmed",
        build: { CtyValue.null(.bool).refined { $0.requireNull() } },
        want: .value(.null(.bool))
      ),
      Case(
        name: "known null value cannot be refined as not null",
        build: { CtyValue.null(.bool).refinedAsNotNull() },
        want: .panic("refining null value as non-null")
      ),

      // String refinements
      Case(
        name: "unknown string can be refined with a prefix",
        build: { CtyValue.unknown(.string).refined { $0.requirePrefix("foo-") } },
        want: .value(CtyValue.unknown(.string).refined { $0.requirePrefix(exactly: "foo-") })
      ),
      Case(
        name: "string prefix gets truncated if it might combine (latin diacritics)",
        build: { CtyValue.unknown(.string).refined { $0.requirePrefix("foo") } },
        want: .value(CtyValue.unknown(.string).refined { $0.requirePrefix(exactly: "fo") })
      ),
      Case(
        name: "string prefix gets truncated if it might combine (emoji sequences)",
        // "😶" can combine with "clouds" to give "face in clouds".
        build: { CtyValue.unknown(.string).refined { $0.requirePrefix("a😶") } },
        want: .value(CtyValue.unknown(.string).refined { $0.requirePrefix(exactly: "a") })
      ),
      Case(
        name: "string prefix forced despite possibility of combining",
        build: { CtyValue.unknown(.string).refined { $0.requirePrefix(exactly: "foo") } },
        want: .value(CtyValue.unknown(.string).refined { $0.requirePrefix(exactly: "foo") })
      ),
      Case(
        name: "a string prefix can be extended",
        build: {
          CtyValue.unknown(.string).refined {
            $0.requirePrefix(exactly: "foo-")
            $0.requirePrefix(exactly: "foo-bar-")
          }
        },
        want: .value(CtyValue.unknown(.string).refined { $0.requirePrefix(exactly: "foo-bar-") })
      ),
      Case(
        name: "cannot provide a string prefix that conflicts with existing refinement",
        build: {
          CtyValue.unknown(.string).refined {
            $0.requirePrefix(exactly: "foo-")
            $0.requirePrefix(exactly: "bar-")
          }
        },
        want: .panic("refined prefix is inconsistent with previous refined prefix")
      ),
      Case(
        name: "a known string can have its prefix confirmed",
        build: { CtyValue.string("foo-baz").refined { $0.requirePrefix(exactly: "foo-") } },
        want: .value(.string("foo-baz"))
      ),
      Case(
        name: "a known string does not accept a conflicting prefix",
        build: { CtyValue.string("foo-baz").refined { $0.requirePrefix(exactly: "bar-") } },
        want: .panic("refined prefix is inconsistent with known value")
      ),
      Case(
        name: "non-string values cannot be refined with string prefix",
        build: { CtyValue.unknown(.number).refined { $0.requirePrefix(exactly: "foo") } },
        want: .panic("cannot refine string prefix for a number value")
      ),

      // Number refinements
      Case(
        name: "unknown number can have refined lower bound",
        build: {
          CtyValue.unknown(.number).refined { $0.limitNumber(from: .inclusive(.number(1))) }
        },
        want: .value(
          CtyValue.unknown(.number).refined { $0.limitNumber(from: .inclusive(.number(1))) })
      ),
      Case(
        name: "unknown number can have refined upper bound",
        build: {
          CtyValue.unknown(.number).refined { $0.limitNumber(to: .inclusive(.number(1))) }
        },
        want: .value(
          CtyValue.unknown(.number).refined { $0.limitNumber(to: .inclusive(.number(1))) })
      ),
      Case(
        name: "unknown number can have refined both bounds",
        build: {
          CtyValue.unknown(.number).refined {
            $0.limitNumber(from: .inclusive(.number(1)))
            $0.limitNumber(to: .exclusive(.number(2)))
          }
        },
        want: .value(
          CtyValue.unknown(.number).refined {
            $0.limitNumber(from: .inclusive(.number(1)))
            $0.limitNumber(to: .exclusive(.number(2)))
          })
      ),
      Case(
        name:
          "refining unknown non-null number with equal upper and lower bound produces known number",
        build: {
          CtyValue.unknown(.number).refined {
            $0.limitNumber(from: .inclusive(.number(1)))
            $0.limitNumber(to: .inclusive(.number(1)))
            $0.excludeNull()
          }
        },
        want: .value(.number(1))
      ),
      Case(
        name: "unknown number cannot have conflicting bounds",
        build: {
          CtyValue.unknown(.number).refined {
            $0.limitNumber(from: .inclusive(.number(2)))
            $0.limitNumber(to: .exclusive(.number(1)))
          }
        },
        want: .panic(
          "number lower bound 2 is greater than upper bound 1")
      ),
      Case(
        name: "known number can have its bounds confirmed",
        build: {
          CtyValue.number(1).refined {
            $0.limitNumber(from: .inclusive(.number(0)))
            $0.limitNumber(to: .inclusive(.number(2)))
            $0.excludeNull()
          }
        },
        want: .value(.number(1))
      ),
      Case(
        name: "can't refine a known number with non-matching bounds",
        build: {
          CtyValue.number(10).refined {
            $0.limitNumber(from: .inclusive(.number(0)))
            $0.limitNumber(to: .inclusive(.number(2)))
            $0.excludeNull()
          }
        },
        want: .panic("refining 10 to be <= 2")
      ),
    ]
    + collectionCases(
      kind: "list", type: .list(.string), empty: .emptyList(of: .string),
      // A non-null list of known length is a known list of unknowns.
      knownLength: (
        "unknown non-null list with known length becomes known list of unknowns",
        .list([.unknown(.string), .unknown(.string)])
      ),
      zeroLength: "unknown non-null list with known zero length becomes known list")
    + collectionCases(
      kind: "map", type: .map(.string), empty: .emptyMap(of: .string),
      knownLength: ("unknown map can be refined with known length", nil),
      zeroLength: "unknown non-null map with known zero length becomes known map")
    + collectionCases(
      kind: "set", type: .set(.string), empty: .emptySet(of: .string),
      knownLength: ("unknown set can be refined with known length", nil),
      zeroLength: "unknown non-null set with known zero length becomes known empty set")

  /// The cases for the length refinements of one collection kind, which
  /// the table repeats for lists, maps and sets. A `nil` result for
  /// `knownLength` means the result is the same refinement, unknown.
  static func collectionCases(
    kind: String, type: CtyType, empty: CtyValue,
    knownLength: (name: String, want: CtyValue?), zeroLength: String
  ) -> [Case] {
    [
      Case(
        name: "unknown \(kind) can be refined with length lower bound",
        build: { CtyValue.unknown(type).refined { $0.limitLength(to: 1...) } },
        want: .value(CtyValue.unknown(type).refined { $0.limitLength(to: 1...) })
      ),
      Case(
        name: "unknown \(kind) can be refined with length upper bound",
        build: { CtyValue.unknown(type).refined { $0.limitLength(to: ...1) } },
        want: .value(CtyValue.unknown(type).refined { $0.limitLength(to: ...1) })
      ),
      Case(
        name: "unknown \(kind) can be refined with length bounds",
        build: {
          CtyValue.unknown(type).refined {
            $0.limitLength(to: 1...)
            $0.limitLength(to: ...3)
          }
        },
        want: .value(
          CtyValue.unknown(type).refined {
            $0.limitLength(to: 1...)
            $0.limitLength(to: ...3)
          })
      ),
      Case(
        name: knownLength.name,
        build: {
          CtyValue.unknown(type).refined {
            $0.excludeNull()
            $0.limitLength(to: 2)
          }
        },
        want: .value(
          knownLength.want
            ?? CtyValue.unknown(type).refined {
              $0.excludeNull()
              $0.limitLength(to: 2)
            })
      ),
      Case(
        name: zeroLength,
        build: {
          CtyValue.unknown(type).refined {
            $0.excludeNull()
            $0.limitLength(to: 0)
          }
        },
        want: .value(empty)
      ),
      Case(
        name: "known \(kind) can have its length confirmed with a refinement",
        build: { empty.refined { $0.limitLength(to: 0) } },
        want: .value(empty)
      ),
      Case(
        name: "cannot refine known \(kind) with conflicting length bounds",
        build: { empty.refined { $0.limitLength(to: 1) } },
        want: .panic("refining collection of length 0 with lower bound 1")
      ),
    ]
  }

  static func build(_ name: String) -> CtyValue {
    guard let testCase = valueRefineCases.first(where: { $0.name == name }) else {
      preconditionFailure("no case named \(name)")
    }
    return testCase.build()
  }

  /// The names of the cases that stop the program, in table order.
  static let stoppingCaseNames: [String] = valueRefineCases.compactMap { testCase in
    if case .panic = testCase.want { testCase.name } else { nil }
  }

  #if !os(WASI)
    /// Runs the case with the name in an exit test, and expects the process to
    /// stop. Swift 6.2 does not let an exit test capture a value, so each case
    /// that stops has an exit test of its own, which finds the case by its
    /// index in `stoppingCaseNames`.
    static func expectStops(_ name: String) async -> ExitTest.Result? {
      switch stoppingCaseNames.firstIndex(of: name) {
      case 0:
        return await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
          _ = UnknownRefinementTests.build(UnknownRefinementTests.stoppingCaseNames[0])
        }
      case 1:
        return await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
          _ = UnknownRefinementTests.build(UnknownRefinementTests.stoppingCaseNames[1])
        }
      case 2:
        return await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
          _ = UnknownRefinementTests.build(UnknownRefinementTests.stoppingCaseNames[2])
        }
      case 3:
        return await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
          _ = UnknownRefinementTests.build(UnknownRefinementTests.stoppingCaseNames[3])
        }
      case 4:
        return await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
          _ = UnknownRefinementTests.build(UnknownRefinementTests.stoppingCaseNames[4])
        }
      case 5:
        return await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
          _ = UnknownRefinementTests.build(UnknownRefinementTests.stoppingCaseNames[5])
        }
      case 6:
        return await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
          _ = UnknownRefinementTests.build(UnknownRefinementTests.stoppingCaseNames[6])
        }
      case 7:
        return await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
          _ = UnknownRefinementTests.build(UnknownRefinementTests.stoppingCaseNames[7])
        }
      case 8:
        return await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
          _ = UnknownRefinementTests.build(UnknownRefinementTests.stoppingCaseNames[8])
        }
      case 9:
        return await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
          _ = UnknownRefinementTests.build(UnknownRefinementTests.stoppingCaseNames[9])
        }
      default:
        Issue.record("No exit test for the case \(name)")
        return nil
      }
    }
  #endif

  @Test("TestValueRefine", arguments: valueRefineCases)
  func valueRefine(_ testCase: Case) async {
    switch testCase.want {
    case .value(let want):
      let got = testCase.build()
      #expect(got == want)
    case .panic(let message):
      #if os(WASI)
        // WASI cannot start the child process of an exit test.
        _ = message
      #else
        let result = await Self.expectStops(testCase.name)
        if let result {
          let stderr = String(decoding: result.standardErrorContent, as: UTF8.self)
          #expect(stderr.contains(message), "stderr: \(stderr)")
        }
      #endif
    }
  }
}
