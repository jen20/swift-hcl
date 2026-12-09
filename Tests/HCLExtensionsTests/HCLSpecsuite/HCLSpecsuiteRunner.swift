import Cty
import Foundation
import HCL
import HCLExtensions

extension HCLSpecsuite {
  /// Runs the tests of a directory of the specsuite.
  final class Runner {
    var parser = HCLParser()
    let baseDirectory: String
    var logBegin: LogBeginCallback?
    var logProblems: LogProblemsCallback?

    init(baseDirectory: String) {
      self.baseDirectory = baseDirectory
    }

    /// Runs every test.
    func run() -> HCLDiagnostics {
      var diagnostics: HCLDiagnostics = []
      for filename in testFilenames() {
        diagnostics.append(contentsOf: runTest(filename))
      }
      return diagnostics
    }

    /// The paths of the `.t` files, in the order that hclspecsuite runs
    /// them: the files of a directory, then its subdirectories, each sorted
    /// by name. An explicit stack walks the directories.
    func testFilenames() -> [String] {
      var result: [String] = []
      var stack = [baseDirectory]
      while let directory = stack.popLast() {
        let names =
          ((try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? [])
          .filter { !$0.hasPrefix(".") }
          .sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        var subdirectories: [String] = []
        for name in names {
          let path = directory + "/" + name
          var isDirectory: ObjCBool = false
          if FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
            isDirectory.boolValue
          {
            subdirectories.append(path)
          }
          if name.hasSuffix(".t") {
            result.append(path)
          }
        }
        stack.append(contentsOf: subdirectories.reversed())
      }
      return result
    }

    func runTest(_ filename: String) -> HCLDiagnostics {
      let prettyName = prettyTestName(filename)
      let (testFile, loadDiagnostics) = loadTestFile(filename).pair
      guard let testFile, !loadDiagnostics.hasErrors else {
        // The test is still logged, so that it is clear which test the
        // diagnostics belong to.
        logBegin?(prettyName, nil)
        if let logProblems {
          logProblems(prettyName, nil, loadDiagnostics)
          return []
        }
        return loadDiagnostics
      }
      var diagnostics = loadDiagnostics

      logBegin?(prettyName, testFile)

      let basePath = String(filename.dropLast(2))
      let specFilename = basePath + ".hcldec"
      let nativeFilename = basePath + ".hcl"
      let jsonFilename = basePath + ".hcl.json"

      // The harness keeps the source of the spec file, although hcldec
      // parses it, so that the diagnostics of hcldec show its source.
      if let source = Self.readFile(specFilename) {
        parser.add(HCLFile(body: HCLMergedBody([]), bytes: source), filename: specFilename)
      } else {
        diagnostics.append(
          HCLDiagnostic(
            severity: .error, summary: "Missing .hcldec file",
            detail: "No specification file for test \(prettyName): \(specFilename) is missing."))
        return diagnostics
      }

      if FileManager.default.fileExists(atPath: nativeFilename) {
        diagnostics.append(contentsOf: runTestInput(specFilename, nativeFilename, testFile))
      }
      if FileManager.default.fileExists(atPath: jsonFilename) {
        diagnostics.append(contentsOf: runTestInput(specFilename, jsonFilename, testFile))
      }

      if let logProblems {
        logProblems(prettyName, nil, diagnostics)
        return []
      }
      return diagnostics
    }

    func runTestInput(
      _ specFilename: String, _ inputFilename: String, _ testFile: TestFile
    ) -> HCLDiagnostics {
      // The harness keeps the source of the input file too, for the
      // diagnostics of hcldec.
      if let source = Self.readFile(inputFilename) {
        parser.add(HCLFile(body: HCLMergedBody([]), bytes: source), filename: inputFilename)
      }

      var diagnostics: HCLDiagnostics = []

      if testFile.checksTraversals {
        let (gotTraversals, variablesDiagnostics) = hcldecVariables(specFilename, inputFilename)
          .pair
        diagnostics.append(contentsOf: variablesDiagnostics)
        if !variablesDiagnostics.hasErrors {
          let expected = testFile.expectedTraversals
          for got in gotTraversals {
            if let match = findTraversalSpec(got, expected) {
              diagnostics.append(
                contentsOf: checkTraversalsMatch(got, filename: inputFilename, match))
            } else {
              diagnostics.append(
                HCLDiagnostic(
                  severity: .error, summary: "Unexpected traversal",
                  detail: "Detected traversal that is not indicated as expected in the test file.",
                  subject: got.sourceRange))
            }
          }

          // The expected traversals that were not found at all.
          for expect in expected where findTraversalForSpec(expect, gotTraversals) == nil {
            diagnostics.append(
              HCLDiagnostic(
                severity: .error, summary: "Missing expected traversal",
                detail: "This expected traversal was not detected.",
                subject: expect.traversal.sourceRange))
          }
        }
      }

      let (value, transformDiagnostics) = hcldecTransform(specFilename, inputFilename).pair
      if testFile.expectedDiagnostics.isEmpty {
        diagnostics.append(contentsOf: transformDiagnostics)
        if transformDiagnostics.hasErrors {
          // hcldec failed, so there is nothing more to check.
          return diagnostics
        }

        if !value.type.conformanceErrors(to: testFile.resultType).isEmpty {
          diagnostics.append(
            HCLDiagnostic(
              severity: .error, summary: "Incorrect result type",
              detail:
                "Input file \(inputFilename) produced \(HCLTypeExpression.typeString(value.type)), but was expecting \(HCLTypeExpression.typeString(testFile.resultType))."
            ))
        }

        if let expected = testFile.result {
          do {
            let comparison = try expected.converted(to: testFile.resultType)
            // cty RawEquals.
            if value != comparison {
              diagnostics.append(
                HCLDiagnostic(
                  severity: .error, summary: "Incorrect result value",
                  detail:
                    "Input file \(inputFilename) produced \(value.debugDescription), but was expecting \(expected.debugDescription)."
                ))
            }
          } catch {
            diagnostics.append(
              HCLDiagnostic(
                severity: .error, summary: "Incorrect type for result value",
                detail: "Result does not conform to the given result type: \(error).",
                subject: testFile.resultRange))
          }
        }
      } else {
        // The test expects diagnostics, so the severities and source ranges
        // of the diagnostics are matched against the expectations.
        struct DiagnosticEntry: Hashable {
          var severity: HCLDiagnosticSeverity
          var range: HCLRange
        }
        // These keep the order of the diagnostics and of the expectations.
        var got: [(DiagnosticEntry, HCLDiagnostic)] = []
        var want: [(DiagnosticEntry, HCLRange)] = []
        for diagnostic in transformDiagnostics {
          guard let subject = diagnostic.subject else {
            // A diagnostic with no source can never be expected, so it
            // passes through, as an operational error of hcldec.
            diagnostics.append(diagnostic)
            continue
          }
          if subject.filename != inputFilename {
            // A problem in another file cannot be expected.
            diagnostics.append(diagnostic)
            continue
          }
          let entry = DiagnosticEntry(severity: diagnostic.severity, range: subject)
          if !got.contains(where: { $0.0 == entry }) {
            got.append((entry, diagnostic))
          }
        }
        for expect in testFile.expectedDiagnostics {
          // The input file is assumed, since no other file can be expected.
          let range = HCLRange(
            filename: inputFilename, start: expect.range.start, end: expect.range.end)
          let entry = DiagnosticEntry(severity: expect.severity, range: range)
          if !want.contains(where: { $0.0 == entry }) {
            want.append((entry, expect.declRange))
          }
        }

        for (gotEntry, diagnostic) in got where !want.contains(where: { $0.0 == gotEntry }) {
          // The diagnostic itself passes through, to show what happened.
          diagnostics.append(diagnostic)
          diagnostics.append(
            HCLDiagnostic(
              severity: .error, summary: "Unexpected diagnostic",
              detail:
                "No \(HCLSpecsuite.severityString(gotEntry.severity)) diagnostic was expected \(HCLSpecsuite.rangeString(gotEntry.range)). The unexpected diagnostic was shown above.",
              subject: gotEntry.range))
        }

        for (wantEntry, declRange) in want where !got.contains(where: { $0.0 == wantEntry }) {
          diagnostics.append(
            HCLDiagnostic(
              severity: .error, summary: "Missing expected diagnostic",
              detail:
                "No \(HCLSpecsuite.severityString(wantEntry.severity)) diagnostic was generated \(HCLSpecsuite.rangeString(wantEntry.range)).",
              subject: declRange))
        }
      }

      return diagnostics
    }

    /// Decodes the input with the spec, as hcldec does with `--with-type`
    /// and `--keep-nulls`, and reads the value back from its JSON.
    func hcldecTransform(
      _ specFile: String, _ inputFile: String
    ) -> HCLResult<CtyValue> {
      let options = HCLDecCommand.Options(specFile: specFile, withType: true)
      switch HCLDecCommand.run(options, inputFiles: [inputFile]) {
      case .failure(let diagnostics):
        return HCLResult(.dynamic, diagnostics: diagnostics)
      case .value(let json):
        // The JSON has the type, so decoding it as the dynamic pseudo-type
        // gives exactly the type that hcldec encoded.
        do {
          return HCLResult(try CtyValue(json: json, as: .dynamic))
        } catch {
          return HCLResult(
            .dynamic,
            diagnostics: [
              HCLDiagnostic(
                severity: .error, summary: "Failed to parse hcldec result",
                detail: "Sub-program hcldec produced an invalid result: \(error).")
            ])
        }
      case .variableReferences:
        preconditionFailure("hcldec gave variable references without --var-refs")
      }
    }

    /// The variable references of the input, as hcldec gives them with
    /// `--var-refs`. The traversals come as they are. They do not go
    /// through JSON, so each index key keeps its type.
    func hcldecVariables(
      _ specFile: String, _ inputFile: String
    ) -> HCLResult<[HCLTraversal]> {
      let options = HCLDecCommand.Options(specFile: specFile, showVariableReferences: true)
      switch HCLDecCommand.run(options, inputFiles: [inputFile]) {
      case .failure(let diagnostics):
        return HCLResult([], diagnostics: diagnostics)
      case .variableReferences(let traversals):
        return HCLResult(traversals)
      case .value:
        preconditionFailure("hcldec gave a value with --var-refs")
      }
    }

    /// The bytes of a file, or `nil` if it cannot be read.
    static func readFile(_ path: String) -> [UInt8]? {
      FileManager.default.contents(atPath: path).map { Array($0) }
    }

    func prettyDirectoryName(_ directory: String) -> String {
      guard directory.hasPrefix(baseDirectory) else { return directory }
      let relative = directory.dropFirst(baseDirectory.count).drop { $0 == "/" }
      return relative.isEmpty ? "." : String(relative)
    }

    /// The name of a test: the path of its `.t` file relative to the base
    /// directory, without the extension.
    func prettyTestName(_ filename: String) -> String {
      let slash = filename.lastIndex(of: "/")
      let directory = slash.map { String(filename[..<$0]) } ?? "."
      let base = slash.map { filename[filename.index(after: $0)...] } ?? filename[...]
      let testName = base.dropLast(2)
      let directoryName = prettyDirectoryName(directory)
      return directoryName == "." ? String(testName) : "\(directoryName)/\(testName)"
    }

    private func findTraversalSpec(
      _ got: HCLTraversal, _ candidates: [TestFile.ExpectTraversal]
    ) -> TestFile.ExpectTraversal? {
      HCLSpecsuite.findTraversalSpec(got, candidates)
    }

    private func findTraversalForSpec(
      _ want: TestFile.ExpectTraversal, _ have: [HCLTraversal]
    ) -> HCLTraversal? {
      HCLSpecsuite.findTraversalForSpec(want, have)
    }

    private func checkTraversalsMatch(
      _ got: HCLTraversal, filename: String, _ match: TestFile.ExpectTraversal
    ) -> HCLDiagnostics {
      HCLSpecsuite.checkTraversalsMatch(got, filename: filename, match)
    }
  }
}
