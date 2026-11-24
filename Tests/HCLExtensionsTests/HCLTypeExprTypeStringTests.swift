import Cty
import HCLExtensions
import Testing

@Suite struct HCLTypeExprTypeStringTests {
  static let tests: [(CtyType, String)] = [
    (.dynamic, "any"),
    (.string, "string"),
    (.number, "number"),
    (.bool, "bool"),
    (.list(.number), "list(number)"),
    (.set(.bool), "set(bool)"),
    (.map(.string), "map(string)"),
    (.emptyObject, "object({})"),
    (.object(["foo": .bool]), "object({foo=bool})"),
    (.object(["foo": .bool, "bar": .string]), "object({bar=string,foo=bool})"),
    (.emptyTuple, "tuple([])"),
    (.tuple([.bool]), "tuple([bool])"),
    (.tuple([.bool, .string]), "tuple([bool,string])"),
    (.list(.dynamic), "list(any)"),
    (.tuple([.dynamic]), "tuple([any])"),
    (.object(["foo": .dynamic]), "object({foo=any})"),
    // An attribute name that is not a valid identifier prints in quotes, for
    // error messages about mismatched types. HCLTypeExpression.type and
    // HCLTypeExpression.typeConstraint do not accept this result.
    (.object(["foo bar baz": .string]), #"object({"foo bar baz"=string})"#),
  ]

  @Test("TestTypeString", arguments: tests)
  func typeString(type: CtyType, want: String) {
    let got = HCLTypeExpression.typeString(type)
    #expect(got == want, "wrong result\ntype: \(type.debugDescription)")
  }
}
