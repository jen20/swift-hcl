import Cty
import CtyStdlib
import Testing

private func numbers(_ values: Double...) throws -> CtyValue {
  try .list(values.map { .number($0) })
}

@Test(
  "TestConcat",
  arguments: try [
    Variadic([.emptyList(of: .number)], .emptyList(of: .number)),
    Variadic([numbers(1, 2, 3)], numbers(1, 2, 3)),
    Variadic([numbers(1), numbers(2, 3)], numbers(1, 2, 3)),
    Variadic([numbers(1), numbers(2, 3).marked("a")], numbers(1, 2, 3).marked("a")),
    Variadic(
      [numbers(1), .list([CtyValue.number(2).marked("b"), .number(3)])],
      .list([.number(1), CtyValue.number(2).marked("b"), .number(3)])),
    Variadic(
      [numbers(1).marked("a"), .list([CtyValue.number(2).marked("b"), .number(3)])],
      CtyValue.list([.number(1), CtyValue.number(2).marked("b"), .number(3)]).marked("a")),
    Variadic(
      [
        CtyValue.emptyList(of: .dynamic).marked("a"),
        CtyValue.list([CtyValue.number(2).marked("b"), .number(3)]).marked("c"),
      ],
      CtyValue.list([CtyValue.number(2).marked("b"), .number(3)])
        .withMarks(CtyValueMarks("a", "c"))),
    Variadic(
      [
        CtyValue.emptyList(of: .dynamic).marked("a"),
        CtyValue.tuple([CtyValue.number(2).marked("b"), .number(3)]).marked("c"),
      ],
      CtyValue.tuple([CtyValue.number(2).marked("b"), .number(3)])
        .withMarks(CtyValueMarks("a", "c"))),
    Variadic(
      [numbers(1), .list([.string("foo")]), .list([.true])],
      .list([.string("1"), .string("foo"), .string("true")])),
    Variadic(
      [numbers(1), .list([.string("foo"), .string("bar")])],
      .list([.string("1"), .string("foo"), .string("bar")])),
    Variadic([.emptyTuple], .emptyTuple),
    Variadic(
      [.tuple([.number(1), .true, .number(3)])], .tuple([.number(1), .true, .number(3)])),
    Variadic(
      [.tuple([.number(1)]), .tuple([.true, .number(3)])],
      .tuple([.number(1), .true, .number(3)])),
    Variadic(
      [numbers(1), .tuple([.true, .number(3)])], .tuple([.number(1), .true, .number(3)])),
    Variadic(
      [.tuple([.number(1), .true]), numbers(3)], .tuple([.number(1), .true, .number(3)])),
    // Two lists with unconvertable element types become a tuple.
    Variadic(
      [numbers(1), .list([.emptyList(of: .bool)])], .tuple([.number(1), .emptyList(of: .bool)])),
  ])
func concat(_ test: Variadic) {
  expectResult(test.want) {
    try CtyFunction.concat.call(test.values)
  }
}

@Test(
  "TestRange",
  arguments: try [
    // One argument
    Variadic([.number(5)], numbers(0, 1, 2, 3, 4)),
    Variadic([.number(-5)], numbers(0, -1, -2, -3, -4)),
    Variadic([.number(1)], numbers(0)),
    Variadic([.number(0)], .emptyList(of: .number)),
    // 5 < 5.5
    Variadic([try! .number(parsing: "5.5")], numbers(0, 1, 2, 3, 4, 5)),
    // Two arguments
    Variadic([.number(1), .number(5)], numbers(1, 2, 3, 4)),
    Variadic([.number(5), .number(1)], numbers(5, 4, 3, 2)),
    Variadic([.number(1.5), .number(5)], numbers(1.5, 2.5, 3.5, 4.5)),
    Variadic([.number(1), .number(2)], numbers(1)),
    Variadic([.number(1), .number(1)], .emptyList(of: .number)),
    // Three arguments
    Variadic([.number(0), .number(5), .number(2)], numbers(0, 2, 4)),
    Variadic([.number(0), .number(5), .number(1)], numbers(0, 1, 2, 3, 4)),
    Variadic([.number(0), .number(1), .number(1)], numbers(0)),
    Variadic([.number(0), .number(0), .number(1)], .emptyList(of: .number)),
    Variadic([.number(5), .number(0), .number(-1)], numbers(5, 4, 3, 2, 1)),
    Variadic(
      [.number(0), .number(5), .number(0.5)],
      numbers(0, 0.5, 1, 1.5, 2, 2.5, 3, 3.5, 4, 4.5)),
  ])
func range(_ test: Variadic) {
  expectResult(test.want) {
    try CtyFunction.range.call(test.values)
  }
}
