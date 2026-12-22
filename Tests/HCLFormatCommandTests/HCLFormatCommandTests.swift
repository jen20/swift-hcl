import Foundation
import Testing

@testable import HCLFormatCommand

@Suite struct HCLFormatCommandTests {
  /// Runs the command on a file with the source, and gives the status and the
  /// content of the file after it.
  private func run(
    _ arguments: String..., source: String
  ) throws -> (status: HCLFormatCommand.Status, content: String) {
    let file = FileManager.default.temporaryDirectory
      .appendingPathComponent("hclfmt-\(UUID().uuidString).hcl")
    try Data(source.utf8).write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    let options = try HCLFormatCommand.Options(arguments + [file.path])
    let status = try HCLFormatCommand.run(options)
    return (status, try String(contentsOf: file, encoding: .utf8))
  }

  @Test func writesTheCanonicalLayout() throws {
    let result = try run("--write", source: "a=1\nbcd =  2\n")
    #expect(result.status == .success)
    #expect(result.content == "a   = 1\nbcd = 2\n")
  }

  @Test func listsFilesThatAreNotCanonical() throws {
    #expect(try run("--list", source: "a=1\n").status == .notCanonical)
    #expect(try run("--list", source: "a = 1\n").status == .success)
    #expect(try run("--list", source: "a=1\n").content == "a=1\n")
  }

  @Test func leavesAFileWithSyntaxErrors() throws {
    let result = try run("-w", source: "a=\nb=1\n")
    #expect(result.status == .failure)
    #expect(result.content == "a=\nb=1\n")
    #expect(try run("-w", "--skip-check", source: "b=1\n{").status == .success)
  }

  @Test func readsOptions() throws {
    let options = try HCLFormatCommand.Options(["-l", "a.hcl", "--", "-w"])
    #expect(options.lists && !options.writes)
    #expect(options.files == ["a.hcl", "-w"])
    #expect(throws: HCLFormatCommand.UsageError.self) {
      try HCLFormatCommand.Options(["--unknown"])
    }
  }

  #if !os(WASI)
    /// A write through a symbolic link keeps the link, and the permissions of
    /// the file that it points to.
    @Test func writesThroughASymbolicLink() throws {
      let manager = FileManager.default
      let directory = manager.temporaryDirectory.appendingPathComponent(
        "hclfmt-\(UUID().uuidString)")
      try manager.createDirectory(at: directory, withIntermediateDirectories: true)
      defer { try? manager.removeItem(at: directory) }
      let target = directory.appendingPathComponent("target.hcl")
      let link = directory.appendingPathComponent("link.hcl")
      try Data("a=1\n".utf8).write(to: target)
      try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: target.path)
      try manager.createSymbolicLink(at: link, withDestinationURL: target)

      #expect(try HCLFormatCommand.run(.init(["-w", link.path])) == .success)

      #expect(try String(contentsOf: target, encoding: .utf8) == "a = 1\n")
      let mode = try manager.attributesOfItem(atPath: target.path)[.posixPermissions] as? NSNumber
      #expect(mode?.intValue == 0o600)
      #expect(try manager.destinationOfSymbolicLink(atPath: link.path) == target.path)
    }
  #endif
}
