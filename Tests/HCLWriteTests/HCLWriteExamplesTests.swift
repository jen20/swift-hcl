import Cty
import HCL
import HCLWrite
import Testing

@Suite struct HCLWriteExamplesTests {
  @Test("Example_generateFromScratch")
  func generateFromScratch() throws {
    let file = HCLWrite.File()
    let rootBody = file.body
    try rootBody.setAttribute("string", value: .string("bar"))  // changed below
    rootBody.appendNewline()
    try rootBody.setAttribute(
      "object",
      value: .object(["foo": .string("foo"), "bar": .number(5), "baz": .true]))
    try rootBody.setAttribute("string", value: .string("foo"))
    try rootBody.setAttribute("bool", value: .false)
    rootBody.setAttribute("path", traversal: HCLTraversal("env", path: [.attribute("PATH")]))
    rootBody.appendNewline()
    let fooBlock = rootBody.appendBlock(type: "foo", labels: [])
    let fooBody = fooBlock.body
    rootBody.appendBlock(type: "empty", labels: [])
    rootBody.appendNewline()
    let barBlock = rootBody.appendBlock(type: "bar", labels: ["a", "b"])
    let barBody = barBlock.body

    try fooBody.setAttribute("hello", value: .string("world"))

    let bazBlock = barBody.appendBlock(type: "baz", labels: [])
    let bazBody = bazBlock.body
    try bazBody.setAttribute("foo", value: .number(10))
    try bazBody.setAttribute("beep", value: .string("boop"))
    try bazBody.setAttribute("baz", value: .emptyList(of: .string))

    #expect(
      String(decoding: file.bytes, as: UTF8.self) == """
        string = "foo"

        object = {
          bar = 5
          baz = true
          foo = "foo"
        }
        bool = false
        path = env.PATH

        foo {
          hello = "world"
        }
        empty {
        }

        bar "a" "b" {
          baz {
            foo  = 10
            beep = "boop"
            baz  = []
          }
        }

        """)
  }

  @Test("ExampleExpression_RenameVariablePrefix")
  func renameVariablePrefix() throws {
    let source = "foo = a.x + a.y * b.c\nbar = max(a.z, b.c)\n"
    let (parsed, diagnostics) = HCLWrite.parseConfiguration(Array(source.utf8), filename: "").pair
    try #require(!diagnostics.hasErrors, "\(diagnostics)")
    let file = try #require(parsed)

    // Renames the references to variable "a" to "z".
    for attribute in file.body.attributes.values {
      attribute.expression.renameVariablePrefix(["a"], to: ["z"])
    }

    #expect(
      String(decoding: file.bytes, as: UTF8.self)
        == "foo = z.x + z.y * b.c\nbar = max(z.z, b.c)\n")
  }
}
