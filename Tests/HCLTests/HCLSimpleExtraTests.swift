// Loading a file into a Swift type with hclsimple. The expected
// diagnostics are those of Go HCL at the pinned commit, with Go 1.27.

import Cty
import Foundation
import HCL
import Testing

private struct Config: Equatable {
  let foo: String
}

extension Config: HCLDecodable {
  static var hclFields: [HCLField<Self>] { [.attribute("foo", \.foo)] }
  init(from fields: HCLDecodedFields<Self>) { foo = fields[\.foo] }
}

/// Each diagnostic as severity|summary|detail|subject.
private func lines(_ diagnostics: HCLDiagnostics) -> [String] {
  diagnostics.map {
    "\($0.severity == .error ? 1 : 2)|\($0.summary)|\($0.detail)|\($0.subject?.description ?? "<nil>")"
  }
}

private func decodeError(_ filename: String, _ source: String) -> [String] {
  do {
    _ = try HCLDecoder().decode(Config.self, from: Array(source.utf8), filename: filename)
    return []
  } catch {
    return lines(error.diagnostics)
  }
}

private func decodeFileError(_ filename: String) -> [String] {
  do {
    _ = try HCLDecoder().decode(Config.self, contentsOf: filename)
    return []
  } catch {
    return lines(error.diagnostics)
  }
}

/// The message of the C library for the read of a directory.
#if os(WASI)
  let directoryReadError = "bad file descriptor"
#else
  let directoryReadError = "is a directory"
#endif

private func temporaryDirectory() throws -> URL {
  let url = FileManager.default.temporaryDirectory
    .appendingPathComponent("HCLSimpleExtraTests-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  return url
}

@Suite struct HCLSimpleExtraTests {
  @Test(
    "an unsupported suffix",
    arguments: [
      ("x.yaml", #"Cannot read from x.yaml: unrecognized file format suffix ".yaml"."#),
      ("x", #"Cannot read from x: unrecognized file format suffix ""."#),
      ("a.b/x", #"Cannot read from a.b/x: unrecognized file format suffix ""."#),
      ("x.Ä", #"Cannot read from x.Ä: unrecognized file format suffix ".ä"."#),
    ])
  func unsupportedSuffix(filename: String, detail: String) {
    #expect(decodeError(filename, "") == ["1|Unsupported file format|\(detail)|<nil>"])
  }

  @Test func suffixIgnoresCase() throws {
    let config = try HCLDecoder().decode(
      Config.self, from: Array(#"foo = "a""#.utf8), filename: "x.HCL")
    #expect(config == Config(foo: "a"))
  }

  @Test func parseErrorsStopDecoding() {
    #expect(
      decodeError("x.hcl", "foo = ") == [
        "1|Missing expression|Expected the start of an expression, but found the end of the file.|x.hcl:1,7-7"
      ])
    #expect(
      decodeError("x.json", #"{"foo": 1"#) == [
        "1|Unclosed object|No closing brace was found for this JSON object.|x.json:1,1-2",
        "1|Root value must be object|The root value in a JSON-based configuration must be either a JSON object or a JSON array of objects.|x.json:1,1-2",
      ])
  }

  @Test func decodeErrors() {
    #expect(
      decodeError("x.hcl", "bar = 1") == [
        "1|Missing required argument|The argument \"foo\" is required, but no definition was found.|x.hcl:1,1-1",
        "1|Unsupported argument|An argument named \"bar\" is not expected here.|x.hcl:1,1-4",
      ])
    #expect(
      decodeError("x.json", #"{"bar": 1}"#) == [
        "1|Missing required argument|The argument \"foo\" is required, but no definition was found.|x.json:1,10-11",
        "1|Extraneous JSON object property|No argument or block type is named \"bar\".|x.json:1,2-7",
      ])
  }

  @Test func evaluationContext() throws {
    let context = HCLEvaluationContext(variables: ["name": .string("from context")])
    let config = try HCLDecoder(context: context).decode(
      Config.self, from: Array("foo = name".utf8), filename: "x.hcl")
    #expect(config == Config(foo: "from context"))
  }

  @Test func mapTarget() throws {
    let values = try HCLDecoder().decode(
      [String: Int].self, from: Array(#"{"a": 1, "b": 2}"#.utf8), filename: "x.json")
    #expect(values == ["a": 1, "b": 2])
  }

  @Test func missingFile() throws {
    let path = try temporaryDirectory().appendingPathComponent("missing.hcl").path
    #expect(
      decodeFileError(path) == [
        "1|Configuration file not found|The configuration file \(path) does not exist.|<nil>"
      ])
  }

  @Test func directory() throws {
    let url = try temporaryDirectory().appendingPathComponent("dir.hcl")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
    let path = url.path
    #expect(
      decodeFileError(path) == [
        "1|Failed to read configuration|Can't read \(path): read \(path): \(directoryReadError).|<nil>"
      ])
  }

  #if !os(WASI)
    @Test func unreadableFile() throws {
      // The superuser can read the file anyway. Tests that run as root are a
      // problem of the setup, so the test fails instead of skipping.
      try #require(
        getuid() != 0,
        "Run the tests as a user who is not root: root can read a file with no permissions")
      let path = try temporaryDirectory().appendingPathComponent("noperm.hcl").path
      #expect(
        FileManager.default.createFile(
          atPath: path, contents: Data("foo = 1".utf8), attributes: [.posixPermissions: 0]))
      #expect(
        decodeFileError(path) == [
          "1|Failed to read configuration|Can't read \(path): open \(path): permission denied.|<nil>"
        ])
    }
  #endif

  @Test func jsonFile() throws {
    let path = try temporaryDirectory().appendingPathComponent("c.JSON").path
    #expect(FileManager.default.createFile(atPath: path, contents: Data(#"{"foo": "j"}"#.utf8)))
    let config = try HCLDecoder().decode(Config.self, contentsOf: path)
    #expect(config == Config(foo: "j"))
  }

  @Test func errorsKeepTheSourceOfTheFile() throws {
    do {
      _ = try HCLDecoder().decode(Config.self, from: Array("bar = 1\n".utf8), filename: "x.hcl")
      Issue.record("expected an error")
    } catch {
      #expect(error.files["x.hcl"]?.bytes == Array("bar = 1\n".utf8))
      let writer = HCLDiagnosticTextWriter(files: error.files)
      #expect(writer.text(for: error.diagnostics).contains("  1: bar = 1"))
    }
  }

  @Test func fileErrorsKeepTheSourceOfTheFile() throws {
    let path = try temporaryDirectory().appendingPathComponent("c.hcl").path
    #expect(FileManager.default.createFile(atPath: path, contents: Data("foo = \n".utf8)))
    do {
      _ = try HCLDecoder().decode(Config.self, contentsOf: path)
      Issue.record("expected an error")
    } catch {
      #expect(error.files[path]?.bytes == Array("foo = \n".utf8))
      #expect(error.diagnostics.hasErrors)
    }
  }

  @Test func errorsWithNoFileHaveNoSource() {
    do {
      _ = try HCLDecoder().decode(Config.self, from: [], filename: "x.yaml")
      Issue.record("expected an error")
    } catch {
      #expect(error.files.isEmpty)
    }
  }
}
