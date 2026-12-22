// The parser that keeps the files it parsed.

import Foundation
import HCL
import Testing

private func temporaryDirectory() throws -> URL {
  let url = FileManager.default.temporaryDirectory
    .appendingPathComponent("HCLParseExtraTests-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  return url
}

private func attributeNames(_ file: HCLFile?) -> [String] {
  guard let file else { return [] }
  return file.body.attributesOnly().value.keys.sorted()
}

/// Each diagnostic as severity|summary|detail|subject.
private func lines(_ diagnostics: HCLDiagnostics) -> [String] {
  diagnostics.map {
    "\($0.severity == .error ? 1 : 2)|\($0.summary)|\($0.detail)|\($0.subject?.description ?? "<nil>")"
  }
}

@Suite struct HCLParseExtraTests {
  @Test func parseHCL() {
    var parser = HCLParser()
    let (file, diagnostics) = parser.parse(
      Array("a = 1\nb = ".utf8), filename: "a.hcl", as: .native
    ).pair
    #expect(diagnostics.count == 1)
    #expect(diagnostics.first?.summary == "Missing expression")
    #expect(diagnostics.first?.subject?.description == "a.hcl:2,5-5")
    #expect(file.bytes == Array("a = 1\nb = ".utf8))

    // The same invalid source gives the same diagnostics again.
    let (_, repeated) = parser.parse("a = 1\nb = ", filename: "a.hcl", as: .native).pair
    #expect(lines(repeated) == lines(diagnostics))
    #expect(attributeNames(parser.files["a.hcl"]) == attributeNames(file))

    // Corrected source gives its own file, which takes the place of the
    // first one.
    let (again, againDiagnostics) = parser.parse(
      Array("c = 3".utf8), filename: "a.hcl", as: .native
    ).pair
    #expect(againDiagnostics.isEmpty)
    #expect(attributeNames(again) == ["c"])
    #expect(parser.files["a.hcl"]?.bytes == Array("c = 3".utf8))
  }

  @Test func parseJSON() {
    var parser = HCLParser()
    let (file, diagnostics) = parser.parse(Array(#"{"a": 1}"#.utf8), filename: "a.json", as: .json)
      .pair
    #expect(diagnostics.isEmpty)
    #expect(attributeNames(file) == ["a"])

    // The syntax of each call counts, also for the same filename.
    let (again, againDiagnostics) = parser.parse(
      Array("b = 2".utf8), filename: "a.json", as: .native
    ).pair
    #expect(againDiagnostics.isEmpty)
    #expect(attributeNames(again) == ["b"])
    #expect(parser.files["a.json"]?.body.isJSON == false)
  }

  @Test func sourceWithAnUnsupportedExtensionKeepsTheLastFile() {
    var parser = HCLParser()
    _ = parser.parse("a = 1", filename: "a.yaml", as: .native)
    let (file, diagnostics) = parser.parse("b = 2", filename: "a.yaml").pair
    #expect(file == nil)
    #expect(diagnostics.map(\.summary) == ["Unsupported file format"])
    #expect(attributeNames(parser.files["a.yaml"]) == ["a"])
  }

  @Test func sourceIsParsedAgainInTheSyntaxOfItsExtension() {
    var parser = HCLParser()
    #expect(parser.parse("a = ", filename: "a.hcl").diagnostics.hasErrors)
    #expect(parser.parse("a = ", filename: "a.hcl").diagnostics.hasErrors)
    let (file, diagnostics) = parser.parse("b = 2", filename: "a.hcl").pair
    #expect(diagnostics.isEmpty)
    #expect(attributeNames(file) == ["b"])
    #expect(attributeNames(parser.files["a.hcl"]) == ["b"])
  }

  @Test func parseHCLFile() throws {
    let directory = try temporaryDirectory()
    let path = directory.appendingPathComponent("a.hcl").path
    #expect(FileManager.default.createFile(atPath: path, contents: Data("a = 1".utf8)))

    var parser = HCLParser()
    let (file, diagnostics) = parser.parse(contentsOf: path, as: .native).pair
    #expect(diagnostics.isEmpty)
    #expect(attributeNames(file) == ["a"])
    #expect(file?.body.missingItemRange.filename == path)

    // The parser reads a changed file again.
    try Data("b = 2".utf8).write(to: URL(fileURLWithPath: path))
    let (again, againDiagnostics) = parser.parse(contentsOf: path, as: .native).pair
    #expect(againDiagnostics.isEmpty)
    #expect(attributeNames(again) == ["b"])
    #expect(attributeNames(parser.files[path]) == ["b"])
  }

  @Test func parseHCLFileMissing() throws {
    let path = try temporaryDirectory().appendingPathComponent("missing.hcl").path
    var parser = HCLParser()
    let (file, diagnostics) = parser.parse(contentsOf: path, as: .native).pair
    #expect(file == nil)
    #expect(diagnostics.count == 1)
    #expect(diagnostics.first?.severity == .error)
    #expect(diagnostics.first?.summary == "Configuration file not found")
    #expect(diagnostics.first?.detail == "The configuration file \(path) does not exist.")
    #expect(diagnostics.first?.subject == nil)
    #expect(parser.files.isEmpty)
  }

  @Test func parseJSONFile() throws {
    let directory = try temporaryDirectory()
    let path = directory.appendingPathComponent("a.json").path
    #expect(FileManager.default.createFile(atPath: path, contents: Data(#"{"a": 1}"#.utf8)))

    var parser = HCLParser()
    let (file, diagnostics) = parser.parse(contentsOf: path, as: .json).pair
    #expect(diagnostics.isEmpty)
    #expect(attributeNames(file) == ["a"])
    #expect(parser.files.mapValues(\.bytes) == [path: Array(#"{"a": 1}"#.utf8)])
  }

  @Test func parseJSONFileMissing() throws {
    let path = try temporaryDirectory().appendingPathComponent("missing.json").path
    var parser = HCLParser()
    let (file, diagnostics) = parser.parse(contentsOf: path, as: .json).pair
    #expect(file == nil)
    #expect(
      lines(diagnostics) == [
        "1|Configuration file not found|The configuration file \(path) does not exist.|<nil>"
      ])
    #expect(parser.files.isEmpty)
  }

  @Test func parseJSONFileUnreadable() throws {
    let url = try temporaryDirectory().appendingPathComponent("dir.json")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
    let path = url.path
    var parser = HCLParser()
    let (file, diagnostics) = parser.parse(contentsOf: path, as: .json).pair
    #expect(file == nil)
    #expect(
      lines(diagnostics) == [
        "1|Failed to read configuration|Can't read \(path): read \(path): \(directoryReadError).|<nil>"
      ])
    #expect(parser.files.isEmpty)
  }

  @Test(
    "parseFile chooses the syntax from the extension, in any case",
    arguments: [
      ("a.hcl", "a = 1"), ("a.HCL", "a = 1"), ("a.json", #"{"a": 1}"#),
      ("a.Json", #"{"a": 1}"#),
    ])
  func parseFileByExtension(name: String, source: String) throws {
    let path = try temporaryDirectory().appendingPathComponent(name).path
    #expect(FileManager.default.createFile(atPath: path, contents: Data(source.utf8)))

    var parser = HCLParser()
    let (file, diagnostics) = parser.parse(contentsOf: path).pair
    #expect(diagnostics.isEmpty)
    #expect(attributeNames(file) == ["a"])
    #expect(try #require(file).body.isJSON == name.lowercased().hasSuffix(".json"))
  }

  @Test func parseFileUnsupportedExtension() throws {
    let path = try temporaryDirectory().appendingPathComponent("a.yaml").path
    #expect(FileManager.default.createFile(atPath: path, contents: Data("a: 1".utf8)))

    var parser = HCLParser()
    let (file, diagnostics) = parser.parse(contentsOf: path).pair
    #expect(file == nil)
    #expect(
      lines(diagnostics) == [
        "1|Unsupported file format|Cannot read from \(path): unrecognized file format suffix \".yaml\".|<nil>"
      ])
    #expect(parser.files.isEmpty)
  }

  @Test func parseFileMissing() throws {
    let path = try temporaryDirectory().appendingPathComponent("missing.hcl").path
    var parser = HCLParser()
    let (file, diagnostics) = parser.parse(contentsOf: path).pair
    #expect(file == nil)
    #expect(
      lines(diagnostics) == [
        "1|Configuration file not found|The configuration file \(path) does not exist.|<nil>"
      ])
  }

  @Test func parseFileThatIsGoneKeepsTheLastFile() throws {
    let path = try temporaryDirectory().appendingPathComponent("a.json").path
    #expect(FileManager.default.createFile(atPath: path, contents: Data(#"{"a": 1}"#.utf8)))

    var parser = HCLParser()
    _ = parser.parse(contentsOf: path)
    try FileManager.default.removeItem(atPath: path)

    let (again, diagnostics) = parser.parse(contentsOf: path).pair
    #expect(again == nil)
    #expect(diagnostics.map(\.summary) == ["Configuration file not found"])
    #expect(attributeNames(parser.files[path]) == ["a"])
  }

  @Test func addFileSourcesAndFiles() {
    var parser = HCLParser()
    let (other, _) = HCLSyntax.parseConfiguration(Array("x = 1".utf8), filename: "other.hcl").pair
    parser.add(other, filename: "added.hcl")
    _ = parser.parse(Array("a = 1".utf8), filename: "a.hcl", as: .native)

    #expect(
      parser.files.mapValues(\.bytes) == [
        "added.hcl": Array("x = 1".utf8), "a.hcl": Array("a = 1".utf8),
      ])
    #expect(parser.files.keys.sorted() == ["a.hcl", "added.hcl"])
    #expect(attributeNames(parser.files["added.hcl"]) == ["x"])

    // A parse takes the place of an added file with the same name.
    let (file, diagnostics) = parser.parse(Array("y = 2".utf8), filename: "added.hcl", as: .native)
      .pair
    #expect(diagnostics.isEmpty)
    #expect(attributeNames(file) == ["y"])
    #expect(attributeNames(parser.files["added.hcl"]) == ["y"])
  }
}
