import Cty
import HCL
import HCLExtensions
import Testing

private let variablesSource = """


  # We have some references to things inside the "val" attribute inside each
  # of our "b" blocks, which should be included in the result of WalkVariables
  # but not WalkExpandVariables.

  a {
    dynamic "b" {
      for_each = [for i, v in some_list_0: "${i}=${v},${baz}"]
      labels = ["${b.value} ${something_else_0}"]
      content {
        val = "${b.value} ${something_else_1}"
      }
    }
  }

  dynamic "a" {
    for_each = some_list_1

    content {
      b "foo" {
        val = "${a.value} ${something_else_2}"
      }

      dynamic "b" {
        for_each = some_list_2
        iterator = dyn_b
        labels = ["${a.value} ${dyn_b.value} ${b} ${something_else_3}"]
        content {
          val = "${a.value} ${dyn_b.value} ${something_else_4}"
        }
      }
    }
  }

  dynamic "a" {
    for_each = some_list_3
    iterator = dyn_a

    content {
      b "foo" {
        val = "${dyn_a.value} ${something_else_5}"
      }

      dynamic "b" {
        for_each = some_list_4
        labels = ["${dyn_a.value} ${b.value} ${a} ${something_else_6}"]
        content {
          val = "${dyn_a.value} ${b.value} ${something_else_7}"
        }
      }
    }
  }

  """

private let variablesSpec = HCLSpec.blockList(
  "a", content: .blockMap("b", labels: ["key"], content: .attribute("val", as: .string)))

private func parsedBody() throws -> any HCLBody {
  let (file, diagnostics) = HCLSyntax.parseConfiguration(
    Array(variablesSource.utf8), filename: "", start: HCLPosition(line: 0, column: 0, byte: 0)
  ).pair
  try #require(diagnostics.isEmpty, "unexpected diagnostics during parse: \(diagnostics)")
  return file.body
}

@Test("TestVariables/WalkVariables")
func walkVariables() throws {
  let got = try parsedBody().dynamicBlockVariables(for: variablesSpec).map(\.rootName)
  // The walk goes one level of blocks at a time: first the root, then the
  // first child of the root, then the first child of that, and so on.
  #expect(
    got == [
      "some_list_1",
      "some_list_3",
      "some_list_0",
      "baz",
      "something_else_0",
      "something_else_1",  // Not in expansionVariables: only in content.
      "some_list_2",
      "b",  // The iterator is dyn_b here.
      "something_else_3",
      "something_else_2",  // Not in expansionVariables: only in content.
      "something_else_4",  // Not in expansionVariables: only in content.
      "some_list_4",
      "a",  // The iterator is dyn_a here.
      "something_else_6",
      "something_else_5",  // Not in expansionVariables: only in content.
      "something_else_7",  // Not in expansionVariables: only in content.
    ])
}

@Test("TestVariables/WalkExpandVariables")
func walkExpandVariables() throws {
  let got = try parsedBody().dynamicBlockVariables(for: variablesSpec, scope: .expansionOnly).map(
    \.rootName)
  #expect(
    got == [
      "some_list_1",
      "some_list_3",
      "some_list_0",
      "baz",
      "something_else_0",
      "some_list_2",
      "b",  // The iterator is dyn_b here.
      "something_else_3",
      "some_list_4",
      "a",  // The iterator is dyn_a here.
      "something_else_6",
    ])
}

@Test func variablesWithASchemaForEachBlock() throws {
  var paths: [[String]] = []
  let got = try parsedBody().dynamicBlockVariables(scope: .expansionOnly) { blockTypes, _ in
    paths.append(blockTypes)
    switch blockTypes {
    case []: return HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "a")])
    case ["a"]: return HCLBodySchema()
    default: return nil
    }
  }
  #expect(paths.first == [])
  #expect(Set(paths) == [[], ["a"], ["a", "b"]])
  #expect(
    got.map(\.rootName)
      == variablesSpecResult(try parsedBody()))
}

private func variablesSpecResult(_ body: any HCLBody) -> [String] {
  body.dynamicBlockVariables(for: variablesSpec, scope: .expansionOnly).map(\.rootName)
}
