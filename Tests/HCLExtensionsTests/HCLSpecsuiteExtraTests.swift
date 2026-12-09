// The specsuite has no failing test. These run the harness on small
// suites that fail in each way it reports, so that a broken harness
// cannot pass the specsuite silently.

import HCL
import Testing

@Suite struct HCLSpecsuiteExtraTests {
  static let spec = """
    variables {
      foo = {
        bar = "x"
      }
    }

    attr {
      name = "a"
      type = any
    }

    """

  static func expectTraversal(_ reference: String, start: (Int, Int, Int)) -> String {
    """
    traversals {
      expect {
        ref = \(reference)
        from {
          line   = \(start.0)
          column = \(start.1)
          byte   = \(start.2)
        }
        to {
          line   = 1
          column = 12
          byte   = 11
        }
      }
    }

    """
  }

  /// Runs one test, `t.t`, with the files and gives the summaries of the
  /// problems, and their text with each run of whitespace made one space.
  ///
  /// The text writer wraps lines at 80 columns, and the details contain the
  /// path of the temporary directory. That path is long on macOS and short on
  /// Linux, so the lines break at different words.
  func run(_ files: [String: String]) throws -> (summaries: [String], text: String) {
    let directory = try TemporaryDirectory()
    for (name, text) in files {
      try directory.write(name, text)
    }
    let runner = HCLSpecsuite.Runner(baseDirectory: directory.path)
    #expect(runner.testFilenames() == [directory.path + "/t.t"])
    #expect(runner.prettyTestName(directory.path + "/t.t") == "t")
    let diagnostics = runner.runTest(directory.path + "/t.t")
    let text = runner.diagnosticText(diagnostics)
      .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    return (diagnostics.map(\.summary), text)
  }

  @Test func passes() throws {
    let (summaries, _) = try run([
      "t.t": "result = \"x\"\n" + Self.expectTraversal("foo.bar", start: (1, 5, 4)),
      "t.hcldec": Self.spec,
      "t.hcl": "a = foo.bar\n",
    ])
    #expect(summaries == [])
  }

  @Test func incorrectResultValue() throws {
    let (summaries, text) = try run([
      "t.t": "result = \"y\"\n",
      "t.hcldec": Self.spec,
      "t.hcl": "a = foo.bar\n",
    ])
    #expect(summaries == ["Incorrect result value"])
    #expect(
      text.contains(#"produced CtyValue(string: "x"), but was expecting CtyValue(string: "y")"#))
  }

  @Test func incorrectResultValueOfJSONInput() throws {
    let (summaries, text) = try run([
      "t.t": "result = \"x\"\n",
      "t.hcldec": Self.spec,
      "t.hcl": "a = foo.bar\n",
      "t.hcl.json": #"{"a": "z"}"#,
    ])
    #expect(summaries == ["Incorrect result value"])
    #expect(text.contains("t.hcl.json"))
    #expect(!text.contains("t.hcl produced"))
  }

  @Test func incorrectResultType() throws {
    let (summaries, text) = try run([
      "t.t": "result_type = object({b = string})\n",
      "t.hcldec": "object {\n  attr \"a\" {\n    type = string\n  }\n}\n",
      "t.hcl": "a = \"x\"\n",
    ])
    #expect(summaries == ["Incorrect result type"])
    #expect(text.contains("produced object({a=string}), but was expecting object({b=string})."))
  }

  @Test func missingAndUnexpectedDiagnostics() throws {
    let (summaries, _) = try run([
      "t.t": """
      diagnostics {
        error {
          from {
            line   = 1
            column = 1
            byte   = 0
          }
          to {
            line   = 1
            column = 2
            byte   = 1
          }
        }
      }

      """,
      "t.hcldec": "attr {\n  name = \"a\"\n  type = number\n}\n",
      "t.hcl": "a = \"x\"\n",
    ])
    #expect(
      summaries == [
        "Incorrect attribute value type", "Unexpected diagnostic", "Missing expected diagnostic",
      ])
  }

  @Test func expectedDiagnostic() throws {
    let (summaries, _) = try run([
      "t.t": """
      diagnostics {
        error {
          from {
            line   = 1
            column = 5
            byte   = 4
          }
          to {
            line   = 1
            column = 8
            byte   = 7
          }
        }
      }

      """,
      "t.hcldec": "attr {\n  name = \"a\"\n  type = number\n}\n",
      "t.hcl": "a = \"x\"\n",
    ])
    #expect(summaries == [])
  }

  @Test func incorrectTraversalPosition() throws {
    let (summaries, _) = try run([
      "t.t": "result = \"x\"\n" + Self.expectTraversal("foo.bar", start: (1, 4, 3)),
      "t.hcldec": Self.spec,
      "t.hcl": "a = foo.bar\n",
    ])
    #expect(summaries == ["Incorrect start position in detected traversal"])
  }

  @Test func unexpectedAndMissingTraversals() throws {
    let (summaries, _) = try run([
      "t.t": "result = \"x\"\n" + Self.expectTraversal("foo.baz", start: (1, 5, 4)),
      "t.hcldec": Self.spec,
      "t.hcl": "a = foo.bar\n",
    ])
    #expect(summaries == ["Unexpected traversal", "Missing expected traversal"])
  }

  @Test func missingSpecFile() throws {
    let (summaries, _) = try run(["t.t": "result = 1\n", "t.hcl": ""])
    #expect(summaries == ["Missing .hcldec file"])
  }

  @Test func conflictingExpectations() throws {
    let (summaries, _) = try run([
      "t.t": """
      result = 1
      diagnostics {
        warning {
        }
      }

      """,
      "t.hcldec": "literal {\n  value = 1\n}\n",
    ])
    #expect(summaries == ["Conflicting spec expectations"])
  }
}
