import Cty
import Testing

@Suite struct DescriptionTests {
  @Test(arguments: [
    (CtyType.string, "string"),
    (.dynamic, "any"),
    (.list(.set(.map(.bool))), "list(set(map(bool)))"),
    (.tuple([.string, .number]), "tuple([string, number])"),
    (.emptyTuple, "tuple([])"),
    (.emptyObject, "object({})"),
    (
      .object(["port": .number, "name": .string], optional: ["name"]),
      "object({name = optional(string), port = number})"
    ),
    (.object(["a b": .bool]), #"object({"a b" = bool})"#),
  ])
  func types(type: CtyType, want: String) {
    #expect(type.description == want)
    #expect(type.debugDescription == "CtyType(\(want))")
  }

  @Test(
    arguments: try [
      (CtyValue.string("a\nb"), #""a\nb""#),
      (.number(1.5), "1.5"),
      (.true, "true"),
      (.null(.string), "null(string)"),
      (.dynamic, "unknown(any)"),
      (.list([.number(1), .number(2)]), "[1, 2]"),
      (.set([.number(2), .number(1)]), "set([1, 2])"),
      (.map(["b": .true, "a": .false]), #"{"a" = false, "b" = true}"#),
      (.object(["port": .number(80), "a b": .tuple([])]), #"{"a b" = [], port = 80}"#),
      (CtyValue.string("x").marked("secret"), #""x" (marked "secret")"#),
    ])
  func values(value: CtyValue, want: String) {
    #expect(value.description == want)
    #expect(value.debugDescription == "CtyValue(\(value.type): \(want))")
  }
}
