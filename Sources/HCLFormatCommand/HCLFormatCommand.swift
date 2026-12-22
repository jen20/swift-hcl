import Foundation
import HCL
import HCLWrite

/// The command that formats HCL files. The executable `hclfmt` runs
/// ``main()``.
package struct HCLFormatCommand {
  static let usage = """
    Usage: hclfmt [options] [file ...]

    Changes the spaces in HCL files to the canonical layout. With no files, it
    reads standard input.

    Options:
      -w, --write       Change the files, and print nothing.
      -l, --list        Print the names of the files whose layout is not
                        canonical, and exit with status 3 if there are any.
      --skip-check      Format a file even if it has syntax errors.
      -h, --help        Print this help.
    """

  /// Runs the command with the arguments of the process, and exits.
  package static func main() {
    do {
      let options = try Options(CommandLine.arguments.dropFirst())
      if options.showsHelp {
        print(usage)
        return
      }
      exit(try run(options).rawValue)
    } catch {
      printError("hclfmt: \(error)")
      exit(Status.failure.rawValue)
    }
  }

  enum Status: Int32 {
    case success = 0
    case failure = 1
    case notCanonical = 3
  }

  /// Formats the input, and gives the exit status of the command.
  static func run(_ options: Options) throws -> Status {
    var status = Status.success
    if options.files.isEmpty {
      if options.writes { throw UsageError(message: "--write needs the name of a file") }
      let source = [UInt8](try FileHandle.standardInput.readToEnd() ?? Data())
      return try format(source, name: "<stdin>", options) { _ in }
    }
    for file in options.files {
      // A write goes to the file that a symbolic link points to.
      let url = URL(fileURLWithPath: file).resolvingSymlinksInPath()
      let source = [UInt8](try Data(contentsOf: url))
      let result = try format(source, name: file, options) { formatted in
        #if os(WASI)
          // WASI has no temporary files, so an atomic write is not possible.
          // This write keeps the file, and so keeps its permissions.
          try Data(formatted).write(to: url)
        #else
          // An atomic write leaves the old file in place if it fails.
          let permissions = try FileManager.default.attributesOfItem(atPath: url.path)[
            .posixPermissions]
          try Data(formatted).write(to: url, options: .atomic)
          if let permissions {
            try FileManager.default.setAttributes(
              [.posixPermissions: permissions], ofItemAtPath: url.path)
          }
        #endif
      }
      if status != .failure, result != .success { status = result }
    }
    return status
  }

  /// Formats one source, and prints the result or gives it to `write`.
  private static func format(
    _ source: [UInt8], name: String, _ options: Options, write: ([UInt8]) throws -> Void
  ) throws -> Status {
    if !options.skipsCheck {
      var parser = HCLParser()
      let diagnostics = parser.parse(source, filename: name, as: .native).diagnostics
      if diagnostics.hasErrors {
        printError(HCLDiagnosticTextWriter(files: parser.files).text(for: diagnostics))
        return .failure
      }
    }
    let formatted = HCLWrite.format(source)
    let isCanonical = formatted == source
    if options.writes, !isCanonical { try write(formatted) }
    if options.lists {
      if !isCanonical { print(name) }
      return isCanonical ? .success : .notCanonical
    }
    if !options.writes { try FileHandle.standardOutput.write(contentsOf: Data(formatted)) }
    return .success
  }

  private static func printError(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
  }

  /// A mistake in the arguments of the command.
  struct UsageError: Error, CustomStringConvertible {
    let message: String
    var description: String { "\(message)\n\n\(usage)" }
  }

  /// The arguments of the command.
  struct Options {
    var writes = false
    var lists = false
    var skipsCheck = false
    var showsHelp = false
    var files: [String] = []

    init(_ arguments: some Sequence<String>) throws(UsageError) {
      var acceptsOptions = true
      for argument in arguments {
        guard acceptsOptions, argument.hasPrefix("-") else {
          files.append(argument)
          continue
        }
        switch argument {
        case "-w", "--write": writes = true
        case "-l", "--list": lists = true
        case "--skip-check": skipsCheck = true
        case "-h", "--help": showsHelp = true
        case "--": acceptsOptions = false
        default: throw UsageError(message: "unknown option \(argument)")
        }
      }
    }
  }
}
