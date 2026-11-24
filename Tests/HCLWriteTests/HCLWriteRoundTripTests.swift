import Cty
import CtyStdlib
import HCL
import HCLWrite
import Testing

private let verbatimCases = [
  "",
  "foo = 1\n",
  """

  foobar = 1
  baz    = 1

  """,
  """

  # this file is awesome

  # tossed salads and scrambled eggs
  foobar = 1
  baz    = 1

  block {
    a = "a"
    b = "b"
    c = "c"
    d = "d"

    subblock {
    }

    subblock {
      e = "e"
    }
  }

  # and they all lived happily ever after

  """,
]

private let formatCases = [
  "",
  "\n\n\n",
  "a=1\n",
  "a=\"hello\"\n",
  "a=\"${hello} world\"\n",
  "a=upper(\"hello\")\n",
  "a=upper(hello)\n",
  "a=[1,2,3,4,five]\n",
  "a={greeting=hello}\n",
  "a={\ngreeting=hello\n}\n",
  "a={\ngreeting=hello}\n",
  "a={greeting=hello\n}\n",
  "a={greeting=hello,number=five,sarcastic=\"${upper(hello)}\"\n}\n",
  "a={\ngreeting=hello\nnumber=five\nsarcastic=\"${upper(hello)}\"\n}\n",
  "a=<<EOT\nhello\nEOT\n\n",
  "a=[<<EOT\nhello\nEOT\n]\n",
  "a=[\n<<EOT\nhello\nEOT\n]\n",
  "a=[\n]\n",
  "a=1\nb=2\nc=3\n",
  "a=\"${\n5\n}\"\n",
]

@Suite struct HCLWriteRoundTripTests {
  @Test("TestRoundTripVerbatim", arguments: verbatimCases)
  func verbatim(_ source: String) throws {
    let file = try mustParseConfig(source)
    let result = file.bytes
    #expect(result.count == source.utf8.count)
    #expect(String(decoding: result, as: UTF8.self) == source)
  }

  @Test("TestRoundTripFormat", arguments: formatCases)
  func format(_ source: String) throws {
    // The formatter must not change the meaning of the attributes.
    let context = HCLEvaluationContext(
      variables: ["hello": .string("hello"), "five": .number(5)],
      functions: ["upper": CtyFunction.upper])

    func attributesAsObject(_ source: [UInt8], _ phase: String) throws -> CtyValue {
      let (file, diagnostics) = HCLSyntax.parseConfiguration(source, filename: "").pair
      #expect(diagnostics.isEmpty, "parse \(phase): \(diagnostics)")
      let (attributes, attributeDiagnostics) = file.body.attributesOnly().pair
      #expect(attributeDiagnostics.isEmpty, "JustAttributes \(phase): \(attributeDiagnostics)")
      var values: [String: CtyValue] = [:]
      for (name, attribute) in attributes {
        let (value, valueDiagnostics) = attribute.expression.evaluate(in: context).pair
        #expect(valueDiagnostics.isEmpty, "evaluating \(phase): \(valueDiagnostics)")
        values[name] = value
      }
      return .object(values)
    }

    let before = try attributesAsObject(Array(source.utf8), "before")
    let after = try attributesAsObject(HCLWrite.format(Array(source.utf8)), "after")
    #expect(after == before)
  }

  // The thread sanitizer (swift test --sanitize=thread) finds any data
  // race in this test.
  @Test("TestRoundTripSafeConcurrent")
  func safeConcurrent() async throws {
    try await withThrowingTaskGroup(of: Void.self) { group in
      for _ in 0..<2 {
        group.addTask {
          let file = HCLWrite.File()
          try file.body.setAttribute("foo", value: .string("bar"))
        }
      }
      try await group.waitForAll()
    }
  }
}
