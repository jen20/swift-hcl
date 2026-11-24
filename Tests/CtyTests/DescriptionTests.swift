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
}
