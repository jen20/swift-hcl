import Cty
import Testing

/// A case of TestUnify. A `nil` type means that there is no type.
private struct UnifyCase: Sendable, CustomTestStringConvertible {
  let input: [CtyType]
  let wantType: CtyType?
  let wantConversions: [Bool]?

  init(_ input: [CtyType], _ wantType: CtyType?, _ wantConversions: [Bool]?) {
    self.input = input
    self.wantType = wantType
    self.wantConversions = wantConversions
  }

  /// The ID of the case: the list of the input types.
  var testDescription: String {
    "[]cty.Type{" + input.map(\.debugDescription).joined(separator: ", ") + "}"
  }
}

private let unifyCases: [UnifyCase] = [
  UnifyCase(
    [],
    nil,
    nil
  ),
  UnifyCase(
    [.string],
    .string,
    [false]
  ),
  UnifyCase(
    [.number],
    .number,
    [false]
  ),
  UnifyCase(
    [.number, .number],
    .number,
    [false, false]
  ),
  UnifyCase(
    [.number, .string],
    .string,
    [true, false]
  ),
  UnifyCase(
    [.string, .number],
    .string,
    [false, true]
  ),
  UnifyCase(
    [.bool, .string, .number],
    .string,
    [true, false, true]
  ),
  UnifyCase(
    [.bool, .number],
    nil,
    nil
  ),
  UnifyCase(
    [
      .object(["foo": .string]),
      .object(["foo": .string]),
    ],
    .object(["foo": .string]),
    [false, false]
  ),
  UnifyCase(
    [
      .object(["foo": .string]),
      .object(["foo": .number]),
    ],
    .object(["foo": .string]),
    [false, true]
  ),
  UnifyCase(
    [
      .object(["foo": .string]),
      .object(["bar": .number]),
    ],
    .map(.string),
    [true, true]
  ),
  UnifyCase(
    [
      .object(["foo": .string]),
      .emptyObject,
    ],
    .map(.string),
    [true, true]
  ),
  UnifyCase(
    [
      .object(["foo": .bool]),
      .object(["bar": .number]),
    ],
    nil,
    nil
  ),
  UnifyCase(
    [
      .object(["foo": .bool]),
      .object(["foo": .number]),
    ],
    nil,
    nil
  ),
  UnifyCase(
    [
      .tuple([.string]),
      .tuple([.string]),
    ],
    .tuple([.string]),
    [false, false]
  ),
  UnifyCase(
    [
      .tuple([.string]),
      .tuple([.number]),
    ],
    .tuple([.string]),
    [false, true]
  ),
  UnifyCase(
    [
      .tuple([.string]),
      .tuple([.string, .number]),
    ],
    .list(.string),
    [true, true]
  ),
  UnifyCase(
    [
      .tuple([.string]),
      .emptyTuple,
    ],
    .list(.string),
    [true, true]
  ),
  UnifyCase(
    [
      .tuple([.bool]),
      .tuple([.number]),
    ],
    nil,
    nil
  ),
  UnifyCase(
    // objects can unify as map(string) within the tuples
    [
      .tuple([
        .object([
          "a": .string
        ]),
        .object([
          "a": .string
        ]),
      ]),
      .tuple([
        .object([
          "a": .string,
          "b": .string,
        ])
      ]),
    ],
    .list(.map(.string)),
    [true, true]
  ),
  UnifyCase(
    // The second tuple value could be anything, so these do not unify as a
    // list. A unification is possible, but the reference gives no type.
    [
      .tuple([
        .object([
          "a": .string
        ]),
        .dynamic,
      ]),
      .list(.dynamic),
    ],
    nil,
    nil
  ),
  UnifyCase(
    // unifies to the same result as above, since the only difference
    // is the addition of a list
    [
      .list(
        .object([
          "a": .string
        ])),
      .tuple([
        .object([
          "a": .string,
          "b": .string,
        ])
      ]),
      .tuple([
        .object([
          "a": .string,
          "b": .string,
        ]),
        .object([
          "c": .string,
          "d": .string,
        ]),
      ]),
    ],
    .list(.map(.string)),
    [true, true, true]
  ),
  UnifyCase(
    // Ensure the map does not change the unification process
    [
      .list(
        .object([
          "a": .string
        ])),
      .list(.map(.string)),
      .tuple([
        .map(.string),
        .object([
          "a": .string,
          "b": .string,
        ]),
      ]),
    ],
    .list(.map(.string)),
    [true, false, true]
  ),
  UnifyCase(
    // different tuple lengths unify as a list, and the objects can
    // unify as maps
    [
      .tuple([
        .object([
          "a": .string,
          "b": .number,
        ]),
        .object([
          "a": .string,
          "b": .number,
        ]),
      ]),
      .tuple([
        .object([
          "a": .string
        ])
      ]),
    ],
    .list(.map(.string)),
    [true, true]
  ),
  UnifyCase(
    // the equivalent tuple lengths still unify as a tuple, though the
    // objects are unified as a map
    [
      .tuple([
        .object([
          "a": .string,
          "b": .number,
        ])
      ]),
      .tuple([
        .object([
          "a": .string
        ])
      ]),
    ],
    .tuple([.map(.string)]),
    [true, true]
  ),
  UnifyCase(
    // This should unify to like the tuple above
    [
      .list(
        .object([
          "a": .number,
          "b": .string,
        ])
      ),
      .tuple([
        .object([
          "a": .string
        ])
      ]),
    ],
    .list(.map(.string)),
    [true, true]
  ),
  UnifyCase(
    // This should also unify like the previous 2 examples
    [
      .list(
        .object([
          "a": .number,
          "b": .string,
        ])
      ),
      .list(
        .object([
          "a": .string
        ])),
    ],
    .list(.map(.string)),
    [true, true]
  ),
  UnifyCase(
    // Objects and maps should unify along with the surrounding lists
    // and tuples.
    [
      .list(
        .object([
          "a": .object([
            "a": .string
          ]),
          "b": .object([
            "a": .string,
            "b": .string,
          ]),
        ])),
      .list(
        .map(
          .object([
            "a": .string,
            "b": .string,
          ])
        )),
    ],
    .list(.map(.map(.string))),
    [true, true]
  ),
  UnifyCase(
    // objects can unify as maps within objects
    [
      .object([
        "a": .object([
          "a": .string
        ])
      ]),
      .object([
        "a": .object([
          "a": .string,
          "b": .string,
        ])
      ]),
    ],
    .object([
      "a": .map(.string)
    ]),
    [true, true]
  ),
  UnifyCase(
    // nested objects can unify as maps
    [
      .object([
        "a": .object([
          "a": .string
        ]),
        "b": .object([
          "a": .string,
          "b": .string,
        ]),
      ]),
      .map(
        .object([
          "a": .string,
          "b": .string,
        ])
      ),
    ],
    .map(.map(.string)),
    [true, true]
  ),
  UnifyCase(
    // nested tuples and lists can unify along with the surrounding
    // objects and maps
    [
      .object([
        "a": .object([
          "a": .list(.string)
        ]),
        "b": .object([
          "a": .tuple([
            .string
          ]),
          "b": .list(.string),
        ]),
      ]),
      .map(
        .object([
          "a": .list(.string),
          "b": .list(.string),
        ])
      ),
    ],
    .map(.map(.list(.string))),
    [true, true]
  ),
  UnifyCase(
    // objects can unify as maps containing objects when all attributes
    // match
    [
      .object([
        "a": .object([
          "a": .string
        ]),
        "b": .object([
          "a": .string
        ]),
      ]),
      .map(
        .object([
          "a": .string
        ])
      ),
    ],
    .map(
      .object([
        "a": .string
      ])
    ),
    [true, false]
  ),
  UnifyCase(
    // objects can unify as maps with dynamic types
    [
      .object([
        "a": .object([
          "a": .string
        ]),
        "b": .object([
          "a": .string
        ]),
      ]),
      .map(.dynamic),
      .map(
        .object([
          "a": .string
        ])
      ),
    ],
    .map(.dynamic),
    [true, false, true]
  ),
  UnifyCase(
    // deeply nested objects and maps can unify
    [
      .object([
        "a": .object([
          "a": .object([
            "a": .string
          ])
        ]),
        "b": .object([
          "c": .object([
            "d": .string
          ])
        ]),
      ]),
      .map(.map(.map(.string))),
    ],
    .map(.map(.map(.string))),
    [true, false]
  ),
  UnifyCase(
    // deeply nested objects with maps can unify as maps
    [
      .map(.map(.map(.string))),
      .object([
        "a": .object([
          "a": .object([
            "a": .string
          ]),
          "b": .map(.string),
        ]),
        "b": .map(.map(.string)),
      ]),
    ],
    .map(.map(.map(.string))),
    [false, true]
  ),
  UnifyCase(
    [
      .dynamic,
      .tuple([.number]),
    ],
    .dynamic,
    [true, true]
  ),
  UnifyCase(
    [
      .dynamic,
      .object(["num": .number]),
    ],
    .dynamic,
    [true, true]
  ),
  UnifyCase(
    [
      .tuple([.number]),
      .dynamic,
      .object(["num": .number]),
    ],
    nil,
    nil
  ),
]

@Suite struct CtyConvertUnifyTests {
  @Test("TestUnify", arguments: unifyCases)
  fileprivate func unify(_ test: UnifyCase) {
    let got = CtyType.unified(test.input)
    #expect(got?.type == test.wantType)
    #expect(got?.conversions.map { $0 != nil } == test.wantConversions)
  }
}
