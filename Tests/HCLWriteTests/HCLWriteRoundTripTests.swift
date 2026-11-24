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
@Suite struct HCLWriteRoundTripTests {
  @Test("TestRoundTripVerbatim", arguments: verbatimCases)
  func verbatim(_ source: String) throws {
    let file = try mustParseConfig(source)
    let result = file.bytes
    #expect(result.count == source.utf8.count)
    #expect(String(decoding: result, as: UTF8.self) == source)
  }
}
