import Cty
import CtyStdlib
import Testing

@Test(
  "TestSetUnion",
  arguments: try [
    Variadic(
      [
        .emptySet(of: .string)
      ],
      .emptySet(of: .string)
    ),
    Variadic(
      [
        .emptySet(of: .string),
        .emptySet(of: .string),
      ],
      .emptySet(of: .string)
    ),
    Variadic(
      [
        .set([.true]),
        .emptySet(of: .string),
      ],
      .set([.string("true")])
    ),
    Variadic(
      [
        .set([.true]),
        .set([.true]),
        .set([.false]),
      ],
      .set([
        .true,
        .false,
      ])
    ),
    Variadic(
      [
        .set([.string("a")]),
        .set([.string("b")]),
        .set([.string("b"), .string("c")]),
      ],
      .set([
        .string("a"),
        .string("b"),
        .string("c"),
      ])
    ),
    Variadic(
      [
        .set([.true]),
        .emptySet(of: .dynamic),
      ],
      .set([.true])
    ),
    Variadic(
      [
        .set([.emptyObject]),
        .emptySet(of: .dynamic),
      ],
      .set([.emptyObject])
    ),
    Variadic(
      [
        .emptySet(of: .dynamic),
        .emptySet(of: .dynamic),
      ],
      .emptySet(of: .dynamic)
    ),
    Variadic(
      [
        .set([.string("5")]),
        .unknown(.set(.number)),
      ],
      .unknown(.set(.string)).refinedAsNotNull()
    ),
    Variadic(
      [
        .set([.string("5")]),
        .set([.unknown(.string)]),
      ],
      .set([.string("5"), .unknown(.string)])
    ),
  ])
func setUnion(_ test: Variadic) {
  expectResult(test.want) {
    try CtyFunction.setUnion.call(test.values)
  }
}

@Test(
  "TestSetIntersection",
  arguments: try [
    Variadic(
      [
        .emptySet(of: .string)
      ],
      .emptySet(of: .string)
    ),
    Variadic(
      [
        .emptySet(of: .string),
        .emptySet(of: .string),
      ],
      .emptySet(of: .string)
    ),
    Variadic(
      [
        .set([.true]),
        .emptySet(of: .string),
      ],
      .emptySet(of: .string)
    ),
    Variadic(
      [
        .set([.true]),
        .set([.true, .false]),
        .set([.true, .false]),
      ],
      .set([
        .true
      ])
    ),
    Variadic(
      [
        .set([.string("a"), .string("b")]),
        .set([.string("b")]),
        .set([.string("b"), .string("c")]),
      ],
      .set([
        .string("b")
      ])
    ),
    Variadic(
      [
        .set([.true]),
        .emptySet(of: .dynamic),
      ],
      .emptySet(of: .bool)
    ),
    Variadic(
      [
        .set([.emptyObject]),
        .emptySet(of: .dynamic),
      ],
      .emptySet(of: .emptyObject)
    ),
    Variadic(
      [
        .emptySet(of: .dynamic),
        .emptySet(of: .dynamic),
      ],
      .emptySet(of: .dynamic)
    ),
    Variadic(
      [
        .set([.string("5")]),
        .unknown(.set(.number)),
      ],
      .unknown(.set(.string)).refinedAsNotNull()
    ),
    Variadic(
      [
        .set([.string("5")]),
        .set([.unknown(.string)]),
      ],
      .unknown(.set(.string)).refinedAsNotNull()
    ),
  ])
func setIntersection(_ test: Variadic) {
  expectResult(test.want) {
    try CtyFunction.setIntersection.call(test.values)
  }
}

@Test(
  "TestSetSubtract",
  arguments: try [
    Binary(
      .emptySet(of: .string),
      .emptySet(of: .string),
      .emptySet(of: .string)
    ),
    Binary(
      .set([.true]),
      .emptySet(of: .string),
      .set([.string("true")])
    ),
    Binary(
      .set([.true]),
      .set([.false]),
      .set([.true])
    ),
    Binary(
      .set([
        .string("a"),
        .string("b"),
        .string("c"),
      ]),
      .set([
        .string("a"),
        .string("c"),
      ]),
      .set([
        .string("b")
      ])
    ),
    Binary(
      .set([.string("a")]),
      .emptySet(of: .dynamic),
      .set([.string("a")])
    ),
    Binary(
      .set([.emptyObject]),
      .emptySet(of: .dynamic),
      .set([.emptyObject])
    ),
    Binary(
      .emptySet(of: .dynamic),
      .emptySet(of: .dynamic),
      .emptySet(of: .dynamic)
    ),
    Binary(
      .set([.string("5")]),
      .unknown(.set(.number)),
      .unknown(.set(.string)).refinedAsNotNull()
    ),
    Binary(
      .set([.string("5")]),
      .set([.unknown(.string)]),
      .unknown(.set(.string)).refinedAsNotNull()
    ),
  ])
func setSubtract(_ test: Binary) {
  expectResult(
    test.want
  ) {
    try CtyFunction.setSubtract(test.a, test.b)
  }
}

@Test(
  "TestSetSymmetricDifference",
  arguments: try [
    Binary(
      .emptySet(of: .string),
      .emptySet(of: .string),
      .emptySet(of: .string)
    ),
    Binary(
      .set([.true]),
      .emptySet(of: .string),
      .set([.string("true")])
    ),
    Binary(
      .set([.true]),
      .set([.false]),
      .set([.true, .false])
    ),
    Binary(
      .set([
        .string("a"),
        .string("b"),
        .string("c"),
      ]),
      .set([
        .string("a"),
        .string("c"),
      ]),
      .set([
        .string("b")
      ])
    ),
    Binary(
      .set([.string("a")]),
      .emptySet(of: .dynamic),
      .set([.string("a")])
    ),
    Binary(
      .set([.emptyObject]),
      .emptySet(of: .dynamic),
      .set([.emptyObject])
    ),
    Binary(
      .emptySet(of: .dynamic),
      .emptySet(of: .dynamic),
      .emptySet(of: .dynamic)
    ),
    Binary(
      .set([.string("5")]),
      .unknown(.set(.number)),
      .unknown(.set(.string)).refinedAsNotNull()
    ),
    Binary(
      .set([.string("5")]),
      .set([.unknown(.number)]),
      .unknown(.set(.string)).refinedAsNotNull()
    ),
  ])
func setSymmetricDifference(_ test: Binary) {
  expectResult(
    test.want
  ) {
    try CtyFunction.setSymmetricDifference(test.a, test.b)
  }
}
