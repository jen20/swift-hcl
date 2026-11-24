import HCL
import Testing

private let config = """



  resource {
  }

  resource "random_type" {
  }

  resource "null_resource" "baz" {
    name = "foo"
    boz = {
    \tone = "111"
    \ttwo = "22222"
    }
  }

  data "another" "baz" {
    name = "foo"
    boz = {
    \tone = "111"
    \ttwo = "22222"
    }
  }

  """

private let contextStringCases: [(Int, String?)] = [
  (0, nil),
  (2, nil),
  (4, "resource"),
  (17, #"resource "random_type""#),
  (25, #"resource "random_type""#),
  (45, #"resource "null_resource" "baz""#),
  (142, #"data "another" "baz""#),
  (180, #"data "another" "baz""#),
  (99999, nil),
]

@Test("TestNavigationContextString", arguments: contextStringCases)
private func navigationContextString(_ offset: Int, _ want: String?) {
  let (file, diagnostics) = HCLSyntax.parseConfiguration(
    Array(config.utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
  ).pair
  #expect(diagnostics.isEmpty, "\(diagnostics)")
  #expect(file.body.contextDescription(at: offset) == want)
}

// The diagnostic text writer shows the context description of the body of
// a parsed file.
@Test func diagnosticTextShowsBlockContext() {
  let (file, _) = HCLSyntax.parseConfiguration(
    Array("resource \"a\" \"b\" {\n  x = y\n}\n".utf8), filename: "test.hcl"
  ).pair
  let writer = HCLDiagnosticTextWriter(files: ["test.hcl": file])
  let text = writer.text(for: [
    HCLDiagnostic(
      severity: .error, summary: "Oops",
      subject: HCLRange(
        filename: "test.hcl", start: HCLPosition(line: 2, column: 7, byte: 25),
        end: HCLPosition(line: 2, column: 8, byte: 26)))
  ])
  #expect(text.contains(#"on test.hcl line 2, in resource "a" "b":"#), "\(text)")
}
