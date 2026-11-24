import Cty
import TestSupport
import Testing

/// A case of TestConvert.
private struct ConvertCase: Sendable, CustomTestStringConvertible {
  let value: CtyValue
  let type: CtyType
  let want: CtyValue?
  let wantError: String?

  init(value: CtyValue, type: CtyType, want: CtyValue? = nil, wantError: String? = nil) {
    self.value = value
    self.type = type
    self.want = want
    self.wantError = wantError
  }

  /// The ID of the case.
  var testDescription: String { "\(value.debugDescription) to \(type.debugDescription)" }
}

/// The text of an error for a test: the path, then the message.
func errorStringForTesting(_ error: any Error) -> String {
  guard let pathError = error as? CtyPathError else { return "\(error)" }
  let path = pathStringForTesting(pathError.path)
  return path.isEmpty ? pathError.message : "\(path): \(pathError.message)"
}

private func pathStringForTesting(_ path: CtyPath) -> String {
  path.map { step in
    switch step {
    case .attribute(let name): ".\(name)"
    case .index(let key): "[\(goText(key))]"
    }
  }.joined()
}

private let convertCases: [ConvertCase] = try! [
  ConvertCase(
    value: .string("hello"),
    type: .string,
    want: .string("hello")
  ),
  ConvertCase(
    value: .string("1"),
    type: .number,
    want: .number(1)
  ),
  ConvertCase(
    value: .string("1.5"),
    type: .number,
    want: .number(1.5)
  ),
  ConvertCase(
    value: .string("hello"),
    type: .number,
    wantError: #"a number is required"#
  ),
  ConvertCase(
    value: .string("true"),
    type: .bool,
    want: .true
  ),
  ConvertCase(
    value: .string("1"),
    type: .bool,
    want: .true
  ),
  ConvertCase(
    value: .string("false"),
    type: .bool,
    want: .false
  ),
  ConvertCase(
    value: .string("0"),
    type: .bool,
    want: .false
  ),
  ConvertCase(
    value: .string("hello"),
    type: .bool,
    wantError: #"a bool is required"#
  ),
  ConvertCase(
    value: .number(4),
    type: .string,
    want: .string("4")
  ),
  ConvertCase(
    value: .number(3.14159265359),
    type: .string,
    want: .string("3.14159265359")
  ),
  ConvertCase(
    value: .true,
    type: .string,
    want: .string("true")
  ),
  ConvertCase(
    value: .false,
    type: .string,
    want: .string("false")
  ),
  ConvertCase(
    value: .unknown(.string),
    type: .number,
    want: .unknown(.number)
  ),
  ConvertCase(
    value: .unknown(.number),
    type: .string,
    want: .unknown(.string)
  ),
  ConvertCase(
    value: .dynamic,
    type: .string,
    want: .unknown(.string)
  ),
  ConvertCase(
    value: .string("hello"),
    type: .dynamic,
    want: .string("hello")
  ),
  ConvertCase(
    value: .list([
      .number(5),
      .number(10),
    ]),
    type: .list(.string),
    want: .list([
      .string("5"),
      .string("10"),
    ])
  ),
  ConvertCase(
    value: .list([
      .number(5),
      .number(10),
    ]),
    type: .list(.dynamic),
    want: .list([
      .number(5),
      .number(10),
    ])
  ),
  ConvertCase(
    value: .tuple([
      .object([
        "type": .string("ingress"),
        "from_port": .number(-1),
        "to_port": .number(-1),
        "protocol": .string("icmp"),
        "description": .string("ICMP in"),
        "cidr": .tuple([.string("0.0.0.0/0")]),
      ]),
      .object([
        "type": .string("ingress"),
        "from_port": .number(22),
        "to_port": .number(22),
        "protocol": .string("tcp"),
        "description": .string("SSH from Bastion"),
        "source_sg": .string("sg-abc123"),
      ]),
    ]),
    type: .list(.dynamic),
    wantError: #"all list elements must have the same type"#
  ),
  ConvertCase(
    value: .set([
      .string("5"),
      .unknown(.string),
    ]),
    type: .set(.number),
    want: .set([.number(5), .unknown(.number)])
  ),
  ConvertCase(
    value: .set([
      .string("5"),
      .string("10"),
    ]),
    type: .list(.string),
    want: .list([
      // The order is the traversal order of the set.
      .string("10"),
      .string("5"),
    ])
  ),
  ConvertCase(
    value: .set([
      .string("5"),
      .string("10"),
    ]),
    type: .list(.dynamic),
    want: .list([
      // The order is the traversal order of the set.
      .string("10"),
      .string("5"),
    ])
  ),
  ConvertCase(
    value: .set([
      .number(5),
      .number(10),
    ]),
    type: .list(.string),
    want: .list([
      // The order is the traversal order of the set.
      .string("5"),
      .string("10"),
    ])
  ),
  ConvertCase(
    value: .set([
      .string("5"),
      .unknown(.string),
    ]),
    type: .list(.string),
    want: .unknown(.list(.string))
  ),
  ConvertCase(
    value: .set([
      .unknown(.string)
    ]),
    type: .list(.string),
    // We get a known list value this time because even though we
    // don't know the single value that's in the list, we _do_ know
    // that there are no other values in the set for it to coalesce
    // with.
    want: .list([
      .unknown(.string)
    ])
  ),
  ConvertCase(
    value: .list([
      .number(5),
      .number(10),
      .number(10),
    ]),
    type: .set(.string),
    want: .set([
      .string("5"),
      .string("10"),
    ])
  ),
  ConvertCase(
    value: .tuple([
      .number(5),
      .string("hello"),
    ]),
    type: .list(.string),
    want: .list([
      .string("5"),
      .string("hello"),
    ])
  ),
  ConvertCase(
    value: .tuple([
      .number(5),
      .string("12"),
    ]),
    type: .list(.number),
    want: .list([
      .number(5),
      .number(12),
    ])
  ),
  ConvertCase(
    value: .tuple([
      .number(5),
      .number(10),
    ]),
    type: .list(.dynamic),
    want: .list([
      .number(5),
      .number(10),
    ])
  ),
  ConvertCase(
    value: .tuple([
      .number(5),
      .string("hello"),
    ]),
    type: .list(.dynamic),
    want: .list([
      .string("5"),
      .string("hello"),
    ])
  ),
  ConvertCase(
    value: .tuple([
      .number(5),
      .string("hello"),
    ]),
    type: .set(.dynamic),
    want: .set([
      .string("5"),
      .string("hello"),
    ])
  ),
  ConvertCase(
    value: .emptyList(of: .string),
    type: .set(.dynamic),
    want: .emptySet(of: .string)
  ),
  ConvertCase(
    value: .emptySet(of: .string),
    type: .list(.dynamic),
    want: .emptyList(of: .string)
  ),
  ConvertCase(
    value: .object([
      "num": .number(5),
      "str": .string("hello"),
    ]),
    type: .map(.string),
    want: .map([
      "num": .string("5"),
      "str": .string("hello"),
    ])
  ),
  ConvertCase(
    value: .object([
      "num": .number(5),
      "str": .string("12"),
    ]),
    type: .map(.number),
    want: .map([
      "num": .number(5),
      "str": .number(12),
    ])
  ),
  ConvertCase(
    value: .object([
      "num1": .number(5),
      "num2": .number(10),
    ]),
    type: .map(.dynamic),
    want: .map([
      "num1": .number(5),
      "num2": .number(10),
    ])
  ),
  ConvertCase(
    value: .object([
      "num": .number(5),
      "str": .string("hello"),
    ]),
    type: .map(.dynamic),
    want: .map([
      "num": .string("5"),
      "str": .string("hello"),
    ])
  ),
  ConvertCase(
    value: .object([
      "list": .emptyList(of: .bool),
      "tuple": .emptyTuple,
    ]),
    type: .map(.dynamic),
    want: .map([
      "list": .emptyList(of: .bool),
      "tuple": .emptyList(of: .bool),
    ])
  ),
  ConvertCase(
    value: .object([
      "map": .emptyMap(of: .string),
      "obj": .emptyObject,
    ]),
    type: .map(.dynamic),
    want: .map([
      "map": .emptyMap(of: .string),
      "obj": .emptyMap(of: .string),
    ])
  ),
  ConvertCase(
    value: .object([
      "num": .number(5),
      "bool": .true,
    ]),
    type: .map(.dynamic),
    wantError: #"all map elements must have the same type"#
  ),
  ConvertCase(
    value: .map([
      "greeting": .string("Hello"),
      "name": .string("John"),
    ]),
    type: .map(.dynamic),
    want: .map([
      "greeting": .string("Hello"),
      "name": .string("John"),
    ])
  ),
  ConvertCase(
    value: .map([
      "greeting": .string("Hello"),
      "name": .string("John"),
    ]),
    type: .object([
      "greeting": .string,
      "name": .string,
    ]),
    want: .object([
      "greeting": .string("Hello"),
      "name": .string("John"),
    ])
  ),
  ConvertCase(
    value: .map([
      "greeting": .string("Hello"),
      "name": .string("John"),
    ]),
    type: .object([
      "greeting": .list(.string),
      "name": .string,
    ]),
    wantError: #"object required"#
  ),
  ConvertCase(
    value: .map([
      "greeting": .string("Hello"),
      "name": .string("John"),
    ]),
    type: .object([
      "name": .string
    ]),
    want: .object([
      "name": .string("John")
    ])
  ),
  ConvertCase(
    value: .map([
      "name": .string("John")
    ]),
    type: .object([
      "name": .string,
      "greeting": .string,
    ]),
    wantError: #"map has no element for required attribute "greeting""#
  ),
  ConvertCase(
    value: .map([
      "name": .string("John")
    ]),
    type: .object(
      [
        "name": .string,
        "greeting": .string,
      ],
      optional: ["greeting"]
    ),
    want: .object([
      "greeting": .null(.string),
      "name": .string("John"),
    ])
  ),
  ConvertCase(
    value: .map([
      "a": .number(2),
      "b": .number(5),
    ]),
    type: .map(.string),
    want: .map([
      "a": .string("2"),
      "b": .string("5"),
    ])
  ),
  ConvertCase(
    value: .object([
      "foo": .string("foo value"),
      "bar": .string("bar value"),
    ]),
    type: .object([
      "foo": .string
    ]),
    want: .object([
      "foo": .string("foo value")
    ])
  ),
  ConvertCase(
    value: .object([
      "foo": .true
    ]),
    type: .object([
      "foo": .string
    ]),
    want: .object([
      "foo": .string("true")
    ])
  ),
  ConvertCase(
    value: .object([
      "foo": .dynamic
    ]),
    type: .object([
      "foo": .string
    ]),
    want: .object([
      "foo": .unknown(.string)
    ])
  ),
  ConvertCase(
    value: .object([
      "foo": .null(.string)
    ]),
    type: .object([
      "foo": .string
    ]),
    want: .object([
      "foo": .null(.string)
    ])
  ),
  ConvertCase(
    value: .object([
      "foo": .true
    ]),
    type: .object([
      "foo": .dynamic
    ]),
    want: .object([
      "foo": .true
    ])
  ),
  ConvertCase(
    value: .object([
      "bar": .string("bar value")
    ]),
    type: .object([
      "foo": .string
    ]),
    wantError: #"attribute "foo" is required"#
  ),
  ConvertCase(
    value: .object([
      "bar": .string("bar value")
    ]),
    type: .object([
      "foo": .string,
      "baz": .string,
    ]),
    wantError: #"attributes "baz" and "foo" are required"#
  ),
  ConvertCase(
    value: .emptyObject,
    type: .object([
      "foo": .string,
      "bar": .string,
      "baz": .string,
    ]),
    wantError: #"attributes "bar", "baz", and "foo" are required"#
  ),
  ConvertCase(
    value: .object([
      "bar": .string("bar value")
    ]),
    type: .object(
      [
        "foo": .string,
        "bar": .string,
      ],
      optional: ["foo"]
    ),
    want: .object([
      "foo": .null(.string),
      "bar": .string("bar value"),
    ])
  ),
  ConvertCase(
    value: .object([
      "foo": .string("foo value"),
      "bar": .string("bar value"),
    ]),
    type: .object(
      [
        "foo": .string,
        "bar": .string,
      ],
      optional: ["foo"]
    ),
    want: .object([
      "foo": .string("foo value"),
      "bar": .string("bar value"),
    ])
  ),
  ConvertCase(
    value: .emptyObject,
    type: .object(
      [
        "foo": .string,
        "bar": .string,
      ],
      optional: ["foo"]
    ),
    wantError: #"attribute "bar" is required"#
  ),
  ConvertCase(
    value: .null(.dynamic),
    type: .object(
      [
        "foo": .string,
        "bar": .string,
      ],
      optional: ["foo"]
    ),
    want: .null(
      .object([
        "foo": .string,
        "bar": .string,
      ]))
  ),
  ConvertCase(
    value: .list([
      .null(.dynamic),
      .object([
        "bar": .string("bar value")
      ]),
    ]),
    type: .list(
      .object(
        [
          "foo": .string,
          "bar": .string,
        ],
        optional: ["foo"]
      )),
    want: .list([
      .null(
        .object([
          "foo": .string,
          "bar": .string,
        ])),
      .object([
        "foo": .null(.string),
        "bar": .string("bar value"),
      ]),
    ])
  ),
  ConvertCase(
    value: .object([
      "foo": .true
    ]),
    type: .object([
      "foo": .number
    ]),
    wantError: #"attribute "foo": number required, but have bool"#
  ),
  ConvertCase(
    value: .object([
      "foo": .unknown(.bool)
    ]),
    type: .object([
      "foo": .number
    ]),
    wantError: #"attribute "foo": number required, but have bool"#
  ),
  ConvertCase(
    value: .null(.string),
    type: .dynamic,
    want: .null(.string)
  ),
  ConvertCase(
    value: .unknown(.string),
    type: .dynamic,
    want: .unknown(.string)
  ),
  ConvertCase(
    value: .tuple([
      .string("hello")
    ]),
    type: .tuple([
      .string
    ]),
    want: .tuple([
      .string("hello")
    ])
  ),
  ConvertCase(
    value: .tuple([
      .true
    ]),
    type: .tuple([
      .string
    ]),
    want: .tuple([
      .string("true")
    ])
  ),
  ConvertCase(
    value: .tuple([
      .true
    ]),
    type: .emptyTuple,
    wantError: #"tuple required"#
  ),
  ConvertCase(
    value: .emptyTuple,
    type: .tuple([
      .string
    ]),
    wantError: #"tuple required"#
  ),
  ConvertCase(
    value: .emptyTuple,
    type: .set(.string),
    want: .emptySet(of: .string)
  ),

  // Marks on values should propagate, even deeply.
  ConvertCase(
    value: .string("hello").marked(1),
    type: .string,
    want: .string("hello").marked(1)
  ),
  ConvertCase(
    value: .string("true").marked(1),
    type: .bool,
    want: .true.marked(1)
  ),
  ConvertCase(
    value: .tuple([.string("hello").marked(1)]),
    type: .list(.string),
    want: .list([.string("hello").marked(1)])
  ),
  ConvertCase(
    value: .set([
      .string("hello").marked(1),
      .string("hello").marked(2),
    ]),
    type: .set(.string),
    want: .set([.string("hello")]).withMarks(CtyValueMarks(1, 2))
  ),
  ConvertCase(
    value: .object(["foo": .string("hello").marked(1)]),
    type: .map(.string),
    want: .map(["foo": .string("hello").marked(1)])
  ),
  ConvertCase(
    value: .object([
      "foo": .string("hello").marked(1),
      "bar": .string("world").marked(1),
    ]),
    type: .object(["foo": .string]),
    want: .object(["foo": .string("hello").marked(1)])
  ),
  ConvertCase(
    value: .object([
      "foo": .string("hello"),
      "bar": .string("world").marked(1),
    ]),
    type: .object(["foo": .string]),
    want: .object(["foo": .string("hello")])
  ),
  // reduction of https://github.com/hashicorp/terraform/issues/23804
  ConvertCase(
    value: .object([
      "a": .object([
        "x": .tuple([.string("foo")])
      ]),
      "b": .object([
        "x": .tuple([.string("bar")])
      ]),
      "c": .object([
        "x": .tuple([.string("foo"), .string("bar")])
      ]),
    ]),
    type: .map(.map(.dynamic)),
    want: .map([
      "a": .map([
        "x": .list([.string("foo")])
      ]),
      "b": .map([
        "x": .list([.string("bar")])
      ]),
      "c": .map([
        "x": .list([.string("foo"), .string("bar")])
      ]),
    ])
  ),
  // reduction of https://github.com/hashicorp/terraform/issues/24167
  ConvertCase(
    value: .object([
      "a": .object([
        "x": .null(.dynamic)
      ]),
      "b": .object([
        "x": .object([
          "c": .number(1),
          "d": .number(2),
        ])
      ]),
    ]),
    type: .map(
      .map(
        .object([
          "x": .map(.dynamic)
        ])
      )
    ),
    wantError: #"element "b": element "x": attribute "x" is required"#
  ),
  // reduction of https://github.com/hashicorp/terraform/issues/23431
  ConvertCase(
    value: .object([
      "a": .object([
        "x": .string("foo")
      ]),
      "b": .emptyMap(of: .dynamic),
    ]),
    type: .map(.map(.dynamic)),
    want: .map([
      "a": .map([
        "x": .string("foo")
      ]),
      "b": .emptyMap(of: .string),
    ])
  ),
  // reduction of https://github.com/hashicorp/terraform/issues/27269
  ConvertCase(
    value: .tuple([
      .object([
        "a": .null(.dynamic)
      ]),
      .object([
        "a": .object([
          "b": .list([
            .object([
              "c": .string("d")
            ])
          ])
        ])
      ]),
    ]),
    type: .list(
      .object([
        "a": .object([
          "b": .list(
            .object(
              [
                "c": .string,
                "d": .string,
              ], optional: ["d"]))
        ])
      ])),
    want: .list([
      .object([
        "a": .null(
          .object([
            "b": .list(
              .object([
                "c": .string,
                "d": .string,
              ]))
          ]))
      ]),
      .object([
        "a": .object([
          "b": .list([
            .object([
              "c": .string("d"),
              "d": .null(.string),
            ])
          ])
        ])
      ]),
    ])
  ),
  // When converting null values into nested types which include objects
  // with optional attributes, we expect the resulting value to be of a
  // recursively concretized type.
  ConvertCase(
    value: .null(.dynamic),
    type: .object(
      [
        "foo": .object(
          [
            "bar": .string
          ],
          optional: ["bar"]
        )
      ]
    ),
    want: .null(
      .object([
        "foo": .object([
          "bar": .string
        ])
      ]))
  ),
  // The same nested optional attributes flattening should happen for
  // unknown values, too.
  ConvertCase(
    value: .unknown(.dynamic),
    type: .object(
      [
        "foo": .object(
          [
            "bar": .string
          ],
          optional: ["bar"]
        )
      ]
    ),
    want: .unknown(
      .object([
        "foo": .object([
          "bar": .string
        ])
      ]))
  ),
  // https://github.com/hashicorp/terraform/issues/21588:
  ConvertCase(
    value: .tuple([
      .object([
        "a": .emptyObject,
        "b": .number(2),
      ]),
      .object([
        "a": .object(["var1": .string("val1")]),
        "b": .string("2"),
      ]),
    ]),
    type: .list(
      .object([
        "a": .dynamic,
        "b": .string,
      ])),
    want: .list([
      .object([
        "a": .emptyMap(of: .string),
        "b": .string("2"),
      ]),
      .object([
        "a": .map(["var1": .string("val1")]),
        "b": .string("2"),
      ]),
    ])
  ),
  // https://github.com/hashicorp/terraform/issues/24377:
  ConvertCase(
    value: .tuple([
      .list([.string("a")]),
      .string("b"),
      .null(.dynamic),
    ]),
    type: .set(.dynamic),
    wantError: #"all set elements must have the same type"#
  ),
  ConvertCase(
    value: .tuple([
      .list([.string("a")]),
      .string("b"),
      .null(.dynamic),
    ]),
    type: .list(.dynamic),
    wantError: #"all list elements must have the same type"#
  ),
  ConvertCase(
    value: .tuple([
      .list([.string("a")]),
      .string("b"),
    ]),
    type: .set(.dynamic),
    wantError: #"all set elements must have the same type"#
  ),
  ConvertCase(
    value: .tuple([
      .list([.string("a")]),
      .string("b"),
    ]),
    type: .list(.dynamic),
    wantError: #"all list elements must have the same type"#
  ),
  ConvertCase(
    value: .tuple([
      .string("a"),
      .number(9),
      .null(.dynamic),
    ]),
    type: .set(.dynamic),
    want: .set([
      .string("a"),
      .string("9"),
      .null(.dynamic),
    ])
  ),
  ConvertCase(
    value: .tuple([
      .string("a"),
      .number(9),
      .null(.dynamic),
    ]),
    type: .list(.dynamic),
    want: .list([
      .string("a"),
      .string("9"),
      .null(.dynamic),
    ])
  ),
  ConvertCase(
    value: .tuple([
      .null(.dynamic),
      .null(.dynamic),
      .null(.dynamic),
    ]),
    type: .set(.dynamic),
    want: .set([
      .null(.dynamic)
    ])
  ),
  ConvertCase(
    value: .tuple([
      .null(.dynamic),
      .null(.dynamic),
      .null(.dynamic),
    ]),
    type: .list(.dynamic),
    want: .list([
      .null(.dynamic),
      .null(.dynamic),
      .null(.dynamic),
    ])
  ),
  ConvertCase(
    value: .map([
      "a": .string("boop")
      // It's okay to use a map of string to convert to this
      // target type as long as the source map does not include
      // any of the optional attributes that cannot be assigned
      // from a string.
    ]),
    type: .object(
      [
        "a": .string,
        "b": .string,
        "c": .object([
          "d": .string
        ]),
      ], optional: ["b", "c"]),
    want: .object([
      "a": .string("boop"),
      "b": .null(.string),
      "c": .null(
        .object([
          "d": .string
        ])),
    ])
  ),
  ConvertCase(
    value: .map([
      "a": .string("boop")
    ]),
    type: .object(
      [
        "a": .string,
        "b": .string,
        "c": .object([
          "d": .dynamic
        ]),
      ], optional: ["b", "c"]),
    want: .object([
      "a": .string("boop"),
      "b": .null(.string),
      "c": .null(
        .object([
          "d": .dynamic
        ])),
    ])
  ),
  ConvertCase(
    value: .map([
      "a": .string("boop")
    ]),
    type: .object(
      [
        "a": .string,
        "b": .string,
        "c": .dynamic,
      ], optional: ["b", "c"]),
    want: .object([
      "a": .string("boop"),
      "b": .null(.string),
      "c": .null(.dynamic),
    ])
  ),
  ConvertCase(
    value: .map([
      "a": .string("boop"),
      // This case is invalid, because an element of a map of
      // string cannot be assigned to an object-typed attribute.
      "c": .string("foobar"),
    ]),
    type: .object(
      [
        "a": .string,
        "b": .string,
        "c": .object([
          "d": .string
        ]),
      ], optional: ["b", "c"]),
    wantError:
      #"map element type is incompatible with attribute "c": object required, but have string"#
  ),
  ConvertCase(
    value: .tuple([
      .object([
        "d": .number(Double(10)),
        "c": .object([
          "a": .string("foo"),
          "b": .bool(true),
        ]),
      ]),
      .object([
        "d": .number(Double(5)),
        "c": .null(
          .object(
            [
              "a": .string,
              "b": .bool,
            ], optional: ["b"])),
      ]),
    ]),
    type: .set(
      .object(
        [
          "c": .object(
            [
              "a": .string,
              "b": .bool,
            ], optional: ["b"]),
          "d": .number,
        ], optional: ["c"])),
    want: .set([
      .object([
        "d": .number(Double(10)),
        "c": .object([
          "a": .string("foo"),
          "b": .bool(true),
        ]),
      ]),
      .object([
        "d": .number(Double(5)),
        "c": .null(
          .object([
            "a": .string,
            "b": .bool,
          ])),
      ]),
    ])
  ),
  ConvertCase(
    value: .tuple([
      .object([
        "d": .number(Double(10)),
        "c": .object([
          "a": .string("foo"),
          "b": .bool(true),
        ]),
      ]),
      .object([
        "d": .number(Double(5))
      ]),
    ]),
    type: .set(
      .object(
        [
          "c": .object(
            [
              "a": .string,
              "b": .bool,
            ], optional: ["b"]),
          "d": .number,
        ], optional: ["c"])),
    want: .set([
      .object([
        "d": .number(Double(10)),
        "c": .object([
          "a": .string("foo"),
          "b": .bool(true),
        ]),
      ]),
      .object([
        "d": .number(Double(5)),
        "c": .null(
          .object([
            "a": .string,
            "b": .bool,
          ])),
      ]),
    ])
  ),
  ConvertCase(
    value: .map([
      "a": .string("boop")
    ]),
    type: .object(
      [
        "a": .string,
        "b": .string,
        "c": .object([
          "d": .string
        ]),
      ], optional: ["b", "c"]),
    want: .object([
      "a": .string("boop"),
      "b": .null(.string),
      "c": .null(
        .object([
          "d": .string
        ])),
    ])
  ),
  ConvertCase(
    value: .list([
      .object([
        "xs": .list([
          .object([
            "x": .number(Double(1234))
          ])
        ])
      ]),
      .object([
        "xs": .emptyList(
          of: .object([
            "x": .number
          ]))
      ]),
    ]
    ),
    type: .list(
      .object([
        "xs": .list(
          .object(
            [
              "x": .number
            ], optional: ["x"]))
      ])),
    want: .list([
      .object([
        "xs": .list([
          .object([
            "x": .number(Double(1234))
          ])
        ])
      ]),
      .object([
        "xs": .emptyList(
          of: .object([
            "x": .number
          ]))
      ]),
    ]
    )
  ),
  ConvertCase(
    value: .set([
      .object([
        "xs": .set([
          .object([
            "x": .number(Double(1234))
          ])
        ])
      ]),
      .object([
        "xs": .emptySet(
          of: .object([
            "x": .number
          ]))
      ]),
    ]
    ),
    type: .set(
      .object([
        "xs": .set(
          .object(
            [
              "x": .number
            ], optional: ["x"]))
      ])),
    want: .set([
      .object([
        "xs": .set([
          .object([
            "x": .number(Double(1234))
          ])
        ])
      ]),
      .object([
        "xs": .emptySet(
          of: .object([
            "x": .number
          ]))
      ]),
    ]
    )
  ),
  ConvertCase(
    value: .map([
      "foo": .object([
        "xs": .map([
          "nested_foo": .object([
            "x": .number(Double(1234))
          ])
        ])
      ]),
      "bar": .object([
        "xs": .emptyMap(
          of: .object([
            "x": .number
          ]))
      ]),
    ]
    ),
    type: .map(
      .object([
        "xs": .map(
          .object(
            [
              "x": .number
            ], optional: ["x"]))
      ])),
    want: .map([
      "foo": .object([
        "xs": .map([
          "nested_foo": .object([
            "x": .number(Double(1234))
          ])
        ])
      ]),
      "bar": .object([
        "xs": .emptyMap(
          of: .object([
            "x": .number
          ]))
      ]),
    ]
    )
  ),
  // Collections should prefer concrete types over dynamic types.
  ConvertCase(
    value: .emptyList(of: .number),
    type: .list(.dynamic),
    want: .emptyList(of: .number)
  ),
  ConvertCase(
    value: .null(.list(.number)),
    type: .list(.dynamic),
    want: .null(.list(.number))
  ),
  ConvertCase(
    value: .null(.list(.number)),
    type: .set(.dynamic),
    want: .null(.set(.number))
  ),
  ConvertCase(
    value: .emptyMap(of: .number),
    type: .map(.dynamic),
    want: .emptyMap(of: .number)
  ),
  ConvertCase(
    value: .null(.map(.number)),
    type: .map(.dynamic),
    want: .null(.map(.number))
  ),
  ConvertCase(
    value: .null(.map(.number)),
    type: .object([
      "a": .dynamic
    ]),
    want: .null(
      .object([
        "a": .number
      ]))
  ),
  ConvertCase(
    value: .emptySet(of: .number),
    type: .set(.dynamic),
    want: .emptySet(of: .number)
  ),
  ConvertCase(
    value: .null(.set(.number)),
    type: .set(.dynamic),
    want: .null(.set(.number))
  ),
  ConvertCase(
    value: .null(.set(.number)),
    type: .list(.dynamic),
    want: .null(.list(.number))
  ),
  ConvertCase(
    value: .null(
      .object([
        "a": .string
      ])),
    type: .map(.dynamic),
    want: .null(.map(.string))
  ),
  ConvertCase(
    value: .null(
      .object([
        "a": .object([
          "b": .string
        ])
      ])),
    type: .object([
      "a": .object([
        "b": .dynamic
      ])
    ]),
    want: .null(
      .object([
        "a": .object([
          "b": .string
        ])
      ]))
  ),
  ConvertCase(
    value: .null(
      .tuple([
        .string
      ])),
    type: .tuple([
      .dynamic
    ]),
    want: .null(
      .tuple([
        .string
      ]))
  ),
  // Object to map refinements
  ConvertCase(
    value: .unknown(.emptyObject),
    type: .map(.string),
    want: .unknown(.map(.string)).refined { $0.limitLength(to: 0) }
  ),
  ConvertCase(
    value: .unknown(.emptyObject).refinedAsNotNull(),
    type: .map(.string),
    want: .emptyMap(of: .string)
  ),
  ConvertCase(
    value: .unknown(.object(["a": .string])),
    type: .map(.string),
    want: .unknown(.map(.string)).refined { $0.limitLength(to: 1) }
  ),
  ConvertCase(
    value: .unknown(.object(["a": .string])).refinedAsNotNull(),
    type: .map(.string),
    want: .unknown(.map(.string)).refined {
      $0.excludeNull()
      $0.limitLength(to: 1)
    }
  ),

  // Tuple to list refinements
  ConvertCase(
    value: .unknown(.emptyTuple),
    type: .list(.string),
    want: .unknown(.list(.string)).refined { $0.limitLength(to: 0) }
  ),
  ConvertCase(
    value: .unknown(.emptyTuple).refinedAsNotNull(),
    type: .list(.string),
    want: .emptyList(of: .string)
  ),
  ConvertCase(
    value: .unknown(.tuple([.string])),
    type: .list(.string),
    want: .unknown(.list(.string)).refined { $0.limitLength(to: 1) }
  ),
  ConvertCase(
    value: .unknown(.tuple([.string])).refinedAsNotNull(),
    type: .list(.string),
    want: .list([.unknown(.string)])
  ),

  // Tuple to set refinements
  ConvertCase(
    value: .unknown(.emptyTuple),
    type: .set(.string),
    want: .unknown(.set(.string)).refined { $0.limitLength(to: 0) }
  ),
  ConvertCase(
    value: .unknown(.emptyTuple).refinedAsNotNull(),
    type: .set(.string),
    want: .emptySet(of: .string)
  ),
  ConvertCase(
    value: .unknown(.tuple([.string])),
    type: .set(.string),
    want: .unknown(.set(.string)).refined { $0.limitLength(to: 1) }
  ),
  ConvertCase(
    value: .unknown(.tuple([.string])).refinedAsNotNull(),
    type: .set(.string),
    want: .set([.unknown(.string)])
  ),
  ConvertCase(
    value: .unknown(.tuple([.string, .string])),
    type: .set(.string),
    want: .unknown(.set(.string)).refined {
      $0.limitLength(to: 1...)
      $0.limitLength(to: ...2)
    }
  ),
  ConvertCase(
    value: .unknown(.tuple([.string, .string])).refinedAsNotNull(),
    type: .set(.string),
    want: .unknown(.set(.string)).refined {
      $0.excludeNull()
      $0.limitLength(to: 1...)
      $0.limitLength(to: ...2)
    }
  ),

  // Collection to collection refinements
  ConvertCase(
    value: .unknown(.list(.string)).refined {
      $0.limitLength(to: 2...)
      $0.limitLength(to: ...4)
    },
    type: .set(.string),
    want: .unknown(.set(.string)).refined {
      $0.limitLength(to: 1...)
      $0.limitLength(to: ...4)
    }
  ),
  ConvertCase(
    value: .unknown(.list(.string)).refined {
      $0.excludeNull()
      $0.limitLength(to: 2...)
      $0.limitLength(to: ...4)
    },
    type: .set(.string),
    want: .unknown(.set(.string)).refined {
      $0.excludeNull()
      $0.limitLength(to: 1...)
      $0.limitLength(to: ...4)
    }
  ),
  ConvertCase(
    value: .unknown(.set(.string)).refined {
      $0.limitLength(to: 2...)
      $0.limitLength(to: ...4)
    },
    type: .list(.string),
    want: .unknown(.list(.string)).refined {
      $0.limitLength(to: 2...)
      $0.limitLength(to: ...4)
    }
  ),
  ConvertCase(
    value: .unknown(.set(.string)).refined {
      $0.excludeNull()
      $0.limitLength(to: 2...)
      $0.limitLength(to: ...4)
    },
    type: .list(.string),
    want: .unknown(.list(.string)).refined {
      $0.excludeNull()
      $0.limitLength(to: 2...)
      $0.limitLength(to: ...4)
    }
  ),

  // General unknown value refinements
  ConvertCase(
    value: .unknown(.bool).refinedAsNotNull(),
    type: .string,
    want: .unknown(.string).refinedAsNotNull()
  ),

  // Make sure we get valid unknown attribute types when converting from
  // a map to an object with optional attributes.
  ConvertCase(
    value: .object([
      "TTTattr": .unknown(.map(.string))
    ]),
    type: .object([
      "TTTattr": .object(
        [
          "string": .string,
          "set": .set(.string),
          "list": .list(.string),
          "map": .map(.string),
        ], optional: ["set", "list", "map"])
    ]),
    want: .object([
      "TTTattr": .unknown(
        .object([
          "list": .list(.string),
          "map": .map(.string),
          "set": .set(.string),
          "string": .string,
        ]))
    ])
  ),

  ConvertCase(
    value: .tuple([
      .object([
        "optional_map": .emptyObject
      ]),
      .object([
        "optional_map": .emptyMap(
          of: .object([
            "asdf": .string
          ]))
      ]),
    ]),
    type: .set(
      .object(
        [
          "optional_map": .map(
            .object(
              [
                "asdf": .string
              ], optional: ["asdf"]))
        ], optional: ["optional_map"])),
    want: .set([
      .object([
        "optional_map": .emptyMap(
          of: .object([
            "asdf": .string
          ]))
      ]),
      .object([
        "optional_map": .emptyMap(
          of: .object([
            "asdf": .string
          ]))
      ]),
    ])
  ),
]

/// An empty source: the element type of the result has no optional
/// attributes.
private let emptyCollectionCases: [ConvertCase] = [
  ConvertCase(
    value: .emptyList(
      of: .object(
        [
          "a": .string
        ], optional: ["a"])),
    type: .set(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .emptySet(
      of: .object([
        "a": .string
      ]))
  ),
  ConvertCase(
    value: .emptyTuple,
    type: .set(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .emptySet(
      of: .object([
        "a": .string
      ]))
  ),
  ConvertCase(
    value: .emptySet(
      of: .object(
        [
          "a": .string
        ], optional: ["a"])),
    type: .list(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .emptyList(
      of: .object([
        "a": .string
      ]))
  ),
  ConvertCase(
    value: .emptyTuple,
    type: .list(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .emptyList(
      of: .object([
        "a": .string
      ]))
  ),
  ConvertCase(
    value: .emptyObject,
    type: .map(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .emptyMap(
      of: .object([
        "a": .string
      ]))
  ),
  ConvertCase(
    value: .emptyMap(of: .string),
    type: .object(
      [
        "a": .string
      ], optional: ["a"]),
    want: .object([
      "a": .null(.string)
    ])
  ),
]

/// A null source: the type of the null result has no optional attributes.
private let nullCollectionCases: [ConvertCase] = [
  ConvertCase(
    value: .null(
      .list(
        .object(
          [
            "a": .string
          ], optional: ["a"]))),
    type: .set(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .null(
      .set(
        .object([
          "a": .string
        ])))
  ),
  ConvertCase(
    value: .null(.emptyTuple),
    type: .set(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .null(
      .set(
        .object([
          "a": .string
        ])))
  ),
  ConvertCase(
    value: .null(
      .set(
        .object(
          [
            "a": .string
          ], optional: ["a"]))),
    type: .list(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .null(
      .list(
        .object([
          "a": .string
        ])))
  ),
  ConvertCase(
    value: .null(.emptyTuple),
    type: .list(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .null(
      .list(
        .object([
          "a": .string
        ])))
  ),
  ConvertCase(
    value: .null(.emptyObject),
    type: .map(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .null(
      .map(
        .object([
          "a": .string
        ])))
  ),
  ConvertCase(
    value: .null(.map(.string)),
    type: .object(
      [
        "a": .string
      ], optional: ["a"]),
    want: .null(
      .object([
        "a": .string
      ]))
  ),
]

/// A populated source with a null element: the type of the element in the
/// result has no optional attributes.
private let nullElementCases: [ConvertCase] = try! [
  ConvertCase(
    value: .list([
      .null(
        .object(
          [
            "a": .string
          ], optional: ["a"]))
    ]),
    type: .set(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .set([
      .null(
        .object([
          "a": .string
        ]))
    ])
  ),
  ConvertCase(
    value: .tuple([
      .null(
        .object(
          [
            "a": .string
          ], optional: ["a"]))
    ]),
    type: .set(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .set([
      .null(
        .object([
          "a": .string
        ]))
    ])
  ),
  ConvertCase(
    value: .set([
      .null(
        .object(
          [
            "a": .string
          ], optional: ["a"]))
    ]),
    type: .list(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .list([
      .null(
        .object([
          "a": .string
        ]))
    ])
  ),
  ConvertCase(
    value: .tuple([
      .null(
        .object(
          [
            "a": .string
          ], optional: ["a"]))
    ]),
    type: .list(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .list([
      .null(
        .object([
          "a": .string
        ]))
    ])
  ),
  ConvertCase(
    value: .object([
      "object": .null(
        .object(
          [
            "a": .string
          ], optional: ["a"]))
    ]),
    type: .map(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .map([
      "object": .null(
        .object([
          "a": .string
        ]))
    ])
  ),
  ConvertCase(
    value: .map([
      "object": .null(
        .object(
          [
            "a": .string
          ], optional: ["a"]))
    ]),
    type: .object([
      "object": .object(
        [
          "a": .string
        ], optional: ["a"])
    ]),
    want: .object([
      "object": .null(
        .object([
          "a": .string
        ]))
    ])
  ),
  ConvertCase(
    value: .map([
      "object": .null(
        .object(
          [
            "a": .number
          ], optional: ["a"]))
    ]),
    type: .map(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .map([
      "object": .null(
        .object([
          "a": .string
        ]))
    ])
  ),
  ConvertCase(
    value: .tuple([
      .null(
        .object(
          [
            "a": .number
          ], optional: ["a"]))
    ]),
    type: .tuple([
      .object(
        [
          "a": .string
        ], optional: ["a"])
    ]),
    want: .tuple([
      .null(
        .object([
          "a": .string
        ]))
    ])
  ),
]

/// A source whose type is already the target type.
private let matchingTypeCases: [ConvertCase] = try! [
  ConvertCase(
    value: .map([
      "object": .null(
        .object(
          [
            "a": .string
          ], optional: ["a"]))
    ]),
    type: .map(
      .object(
        [
          "a": .string
        ], optional: ["a"])),
    want: .map([
      "object": .null(
        .object([
          "a": .string
        ]))
    ])
  )
]

@Suite struct CtyConvertPublicTests {
  @Test("TestConvert", arguments: convertCases)
  fileprivate func convert(_ test: ConvertCase) {
    check(test)
  }

  /// The type of a converted value never has optional attributes.
  @Suite struct RemovesOptionalAttributes {
    @Test(arguments: emptyCollectionCases)
    fileprivate func fromEmptyCollections(_ test: ConvertCase) { check(test) }

    @Test(arguments: nullCollectionCases)
    fileprivate func fromNullCollections(_ test: ConvertCase) { check(test) }

    @Test(arguments: nullElementCases)
    fileprivate func fromNullElements(_ test: ConvertCase) { check(test) }

    @Test(arguments: matchingTypeCases)
    fileprivate func fromMatchingTypes(_ test: ConvertCase) { check(test) }
  }
}

/// Converts the value of the case, and checks the result or the error.
private func check(_ test: ConvertCase) {
  do {
    let got = try test.value.converted(to: test.type)
    if let wantError = test.wantError {
      Issue.record("conversion succeeded with \(got.debugDescription); want error \(wantError)")
    } else {
      #expect(got == test.want!, "got \(got.debugDescription)")
    }
  } catch {
    #expect(test.wantError != nil, "conversion failed: \(error)")
    if let wantError = test.wantError {
      #expect(errorStringForTesting(error) == wantError)
    }
  }
}
