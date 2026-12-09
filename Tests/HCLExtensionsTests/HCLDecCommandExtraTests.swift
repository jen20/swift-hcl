// These tests run hcldec on spec files that use the declarations and spec
// blocks that the specsuite does not. The expected outputs are those of the
// hcldec program of Go HCL at the pinned commit, run on the same files.

import Cty
import Foundation
import HCL
import Testing

/// A directory of files for one test, deleted at the end.
final class TemporaryDirectory {
  let path: String

  init() throws {
    path =
      FileManager.default.temporaryDirectory
      .appendingPathComponent("swift-hcl-\(UUID().uuidString)").path
    try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
  }

  deinit {
    try? FileManager.default.removeItem(atPath: path)
  }

  /// Writes a file and gives its path.
  @discardableResult
  func write(_ name: String, _ text: String) throws -> String {
    let filePath = path + "/" + name
    try FileManager.default.createDirectory(
      atPath: (filePath as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
    try Data(text.utf8).write(to: URL(fileURLWithPath: filePath))
    return filePath
  }
}

/// The diagnostics in the format of the expected outputs: one line for
/// each, with the base name of the subject's file.
func probeText(_ diagnostics: HCLDiagnostics) -> String {
  diagnostics.map { diagnostic in
    var line =
      "\(diagnostic.severity == .warning ? "warning" : "error") | \(diagnostic.summary) | \(diagnostic.detail)"
    if let subject = diagnostic.subject {
      let name = subject.filename.split(separator: "/").last.map(String.init) ?? ""
      line +=
        " | \(name) \(subject.start.line):\(subject.start.column):\(subject.start.byte)"
        + "-\(subject.end.line):\(subject.end.column):\(subject.end.byte)"
    }
    return line + "\n"
  }.joined()
}

@Suite struct HCLDecCommandExtraTests {
  struct Probe: CustomTestStringConvertible, Sendable {
    var name: String
    var spec: String
    var input: String
    var inputName = "in.hcl"
    var variables: [String] = []
    var showVariableReferences = false
    var want: String

    var testDescription: String { name }
  }

  static let probes: [Probe] = [
    Probe(
      name: "declarations",
      spec: """
        variables {
          greeting = upper("hello")
        }

        function "twice" {
          params = [s]
          result = "${s}${s}"
        }

        object {
          attr "a" {
            type = string
          }
          transform "b" {
            result = upper(nested)
            attr {
              name = "b"
              type = string
            }
          }
          literal "c" {
            value = abs(-2)
          }
          array "d" {
            attr {
              name = "x"
              type = list(number)
            }
            attr {
              name = "y"
              type = any
            }
          }
          default "e" {
            attr {
              name = "e"
              type = string
            }
            literal {
              value = "fallback"
            }
          }
        }

        """,
      input: "a = greeting\nb = \"shout\"\nx = [1, 2]\ny = twice(\"ab\")\n",
      want: """
        VALUE {"value":{"a":"HELLO","b":"SHOUT","c":2,"d":[[1,2],"abab"],"e":"fallback"},\
        "type":["object",{"a":"string","b":"string","c":"number",\
        "d":["tuple",[["list","number"],"string"]],"e":"string"}]}

        """),
    Probe(
      name: "blocks",
      spec: """
        object {
          block_list "l" {
            min_items = 1
            object {
              attr "v" {
                type = number
              }
            }
          }
          block_set "s" {
            block_type = "st"
            attr {
              name = "v"
              type = string
            }
          }
          block_map "m" {
            labels = ["k1", "k2"]
            attr {
              name = "v"
              type = bool
            }
          }
          block "one" {
            required = true
            object {
              attr "v" {
                type = map(string)
              }
            }
          }
        }

        """,
      input:
        "l {\n  v = 1\n}\nl {\n  v = 2\n}\nst {\n  v = \"x\"\n}\nm \"a\" \"b\" {\n  v = true\n}\none {\n  v = { k = \"x\" }\n}\n",
      want: """
        VALUE {"value":{"l":[{"v":1},{"v":2}],"m":{"a":{"b":true}},"one":{"v":{"k":"x"}},"s":["x"]},\
        "type":["object",{"l":["list",["object",{"v":"number"}]],"m":["map",["map","bool"]],\
        "one":["object",{"v":["map","string"]}],"s":["set","string"]}]}

        """),
    Probe(
      name: "min items",
      spec: """
        block_list {
          block_type = "l"
          min_items = 2
          literal {
            value = 1
          }
        }

        """,
      input: "l {}\n",
      want: """
        error | Insufficient l blocks | At least 2 "l" blocks are required. | in.hcl 1:1:0-1:1:0

        """),
    Probe(
      name: "spec errors",
      spec: """
        object {
          array "a" {
            attr {
              type = string
            }
          }
          block_list "b" {
            literal {
              value = 1
            }
            literal {
              value = 2
            }
          }
          block_map "c" {
            labels = ["x"]
            attr {
              name = "v"
              type = any
            }
          }
          block_map "d" {
            labels = []
            literal {
              value = 1
            }
          }
          transform "e" {
            result = nested
          }
          attr "f" {
            type = 5
          }
          default "g" {
          }
        }

        """,
      input: "",
      want: """
        error | Missing name in attribute spec | The name attribute is required, to specify the attribute name that is expected in an input HCL file. | spec.hcldec 3:10:32-3:10:32
        error | Extraneous spec block | A block spec must have exactly one child spec specifying how to decode block contents. | spec.hcldec 11:5:123-11:12:130
        error | Invalid block_map spec | A block_map spec may not contain attributes with type 'any'. | spec.hcldec 15:17:175-15:17:175
        error | Invalid block label name list | A block_map must have at least one label specified. | spec.hcldec 22:17:267-22:17:267
        error | Invalid transform spec | A transform spec block must have exactly one nested spec block. | spec.hcldec 28:17:341-28:17:341
        error | Invalid type expression | A type is required, not number.
        error | Missing spec block | A default block must have at least one nested spec, each specifying a possible outcome. | spec.hcldec 34:15:411-34:15:411

        """),
    Probe(
      name: "two roots",
      spec: "literal {\n  value = 1\n}\nliteral {\n  value = 2\n}\n",
      input: "",
      want: """
        error | Extraneous spec block | A spec file must have exactly one root block specifying how to map to a JSON value. | spec.hcldec 4:1:24-4:8:31

        """),
    Probe(
      name: "no root",
      spec: "",
      input: "",
      want: """
        error | Missing spec block | A spec file must have exactly one root block specifying how to map to a JSON value. | spec.hcldec 1:1:0-1:1:0

        """),
    Probe(
      name: "vars",
      spec: """
        object {
          attr "a" {
            type = number
          }
          attr "b" {
            type = string
          }
        }

        """,
      input: "a = v\nb = fromfile\n",
      variables: [#"{"v": 5}"#, "vars.hcl"],
      want: """
        VALUE {"value":{"a":5,"b":"ff"},"type":["object",{"a":"number","b":"string"}]}

        """),
    Probe(
      name: "no context",
      spec: "attr {\n  name = \"a\"\n  type = any\n}\n",
      input: "a = v\n",
      want: """
        error | Variables not allowed | Variables may not be used here. | in.hcl 1:5:4-1:6:5

        """),
    Probe(
      name: "json input",
      spec: "object {\n  attr \"a\" {\n    type = list(string)\n  }\n}\n",
      input: #"{"a": ["x", "y"]}"#,
      inputName: "in.hcl.json",
      want: """
        VALUE {"value":{"a":["x","y"]},"type":["object",{"a":["list","string"]}]}

        """),
    Probe(
      name: "var refs",
      spec: """
        object {
          attr "a" {
            type = any
          }
          block_list "b" {
            attr {
              name = "c"
              type = any
            }
          }
        }

        """,
      input: "a = foo.bar[0]\nb {\n  c = baz\n}\n",
      showVariableReferences: true,
      want: """
        foo 1:5-1:15 len=3
        baz 3:7-3:10 len=1

        """),
  ]

  @Test(arguments: probes)
  func matchesTheReference(_ probe: Probe) throws {
    let directory = try TemporaryDirectory()
    try directory.write("vars.hcl", "fromfile = \"ff\"\n")
    let specFile = try directory.write("spec.hcldec", probe.spec)
    let inputFile = try directory.write(probe.inputName, probe.input)
    let variables = probe.variables.map { $0.hasPrefix("{") ? $0 : directory.path + "/" + $0 }

    let output = HCLDecCommand.run(
      HCLDecCommand.Options(
        specFile: specFile, variables: variables,
        showVariableReferences: probe.showVariableReferences, withType: true),
      inputFiles: [inputFile])

    let got: String
    switch output {
    case .value(let json):
      got = "VALUE " + String(decoding: json, as: UTF8.self) + "\n"
    case .failure(let diagnostics):
      got = probeText(diagnostics)
    case .variableReferences(let traversals):
      got = traversals.map { traversal in
        let range = traversal.sourceRange
        return
          "\(traversal.rootName) \(range.start.line):\(range.start.column)-\(range.end.line):\(range.end.column) len=\(traversal.path.count + 1)\n"
      }.joined()
    }
    #expect(got == probe.want)
  }

  // Go HCL panics on a default block with one spec, because the warning takes
  // the range of a second block. Here the warning points at the only
  // block, and hcldec decodes as with that block alone. A successful run
  // gives no warnings, as in Go HCL.
  @Test func defaultWithOneSpec() throws {
    let directory = try TemporaryDirectory()
    let specFile = try directory.write(
      "spec.hcldec", "default {\n  literal {\n    value = 1\n  }\n}\n")
    let inputFile = try directory.write("in.hcl", "")

    var parser = HCLParser()
    let (content, diagnostics) = HCLDecCommand.loadSpecFile(specFile, parser: &parser).pair
    #expect(
      probeText(diagnostics)
        == "warning | Useless default block | A default block with only one spec is equivalent to using that spec alone. | spec.hcldec 2:3:12-2:10:19\n"
    )
    #expect(content.rootSpec.impliedType == .number)

    let output = HCLDecCommand.run(
      HCLDecCommand.Options(specFile: specFile), inputFiles: [inputFile])
    guard case .value(let json) = output else {
      Issue.record("got \(output)")
      return
    }
    #expect(String(decoding: json, as: UTF8.self) == "1")
  }
}
