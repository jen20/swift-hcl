// HCLDecCommand is a function that the specsuite harness calls in the same
// process for each input. It has only the parts of hcldec that the harness
// uses.

import Cty
import HCL

/// A version of the hcldec program of Go HCL, which decodes input files
/// with a spec file. Only the specsuite harness uses it.
enum HCLDecCommand {
  /// The options of one run.
  struct Options {
    var specFile: String
    /// Each `--vars` argument: a JSON object, or the name of a file.
    var variables: [String] = []
    /// Whether to give the variable references of the input rather than
    /// its value.
    var showVariableReferences = false
    /// Whether to encode the value with its type, as JSON for the
    /// dynamic pseudo-type.
    var withType = false
  }

  /// What a run gives: what hcldec writes to stdout when it exits with
  /// status 0, or the diagnostics that it writes when it does not.
  enum Output {
    /// The value, as cty JSON. Nulls are always kept, as with
    /// `--keep-nulls`, which the harness passes.
    case value(json: [UInt8])
    /// The variable references, for `--var-refs`. The traversals are given
    /// as they are, not as JSON.
    case variableReferences([HCLTraversal])
    /// The diagnostics, with at least one error. hcldec writes them and
    /// exits with a failure status. A successful run writes no warnings.
    case failure(HCLDiagnostics)
  }

  /// Runs hcldec on the input files. It does not read stdin when there
  /// are no input files.
  static func run(_ options: Options, inputFiles: [String]) -> Output {
    var parser = HCLParser()
    var diagnostics: HCLDiagnostics = []

    let (specContent, specDiagnostics) = loadSpecFile(options.specFile, parser: &parser).pair
    diagnostics.append(contentsOf: specDiagnostics)
    if specDiagnostics.hasErrors {
      return .failure(diagnostics)
    }

    let spec = specContent.rootSpec

    var variables = specContent.variables
    let functions = specContent.functions
    for (index, argument) in options.variables.enumerated() {
      // A JSON object on the command line, or the name of a file of HCL
      // or JSON.
      let (values, valuesDiagnostics) =
        (argument.drop(while: { $0.isWhitespace }).hasPrefix("{")
        ? parseVariablesArgument(argument, index: index, parser: &parser)
        : parseVariablesFile(argument, parser: &parser)).pair
      diagnostics.append(contentsOf: valuesDiagnostics)
      for (name, value) in values ?? [:] {
        variables[name] = value
      }
    }

    // Empty context elements are nil, so that the diagnostics say that
    // variables are not allowed, rather than that one is not found.
    var context: HCLEvaluationContext? = HCLEvaluationContext(
      variables: variables.isEmpty ? nil : variables,
      functions: functions.isEmpty ? nil : functions)
    if variables.isEmpty && functions.isEmpty {
      context = nil
    }

    var bodies: [any HCLBody] = []
    for filename in inputFiles {
      let (file, fileDiagnostics) =
        parser.parse(
          contentsOf: filename, as: filename.hasSuffix(".json") ? .json : .native
        ).pair
      diagnostics.append(contentsOf: fileDiagnostics)
      if let file, !fileDiagnostics.hasErrors {
        bodies.append(file.body)
      }
    }

    if diagnostics.hasErrors {
      return .failure(diagnostics)
    }

    let body: any HCLBody
    switch bodies.count {
    case 0: body = HCLMergedBody([])
    case 1: body = bodies[0]
    default: body = HCLMergedBody(bodies)
    }

    if options.showVariableReferences {
      return .variableReferences(spec.variables(in: body))
    }

    let (value, decodeDiagnostics) = spec.decode(body, in: context).pair
    diagnostics.append(contentsOf: decodeDiagnostics)
    if diagnostics.hasErrors {
      return .failure(diagnostics)
    }

    // With the type, the value is encoded as the dynamic pseudo-type, which
    // makes the encoding include the type.
    let wantType = options.withType ? CtyType.dynamic : value.type
    do {
      return .value(json: try value.jsonEncoded(as: wantType))
    } catch {
      // hcldec prints "Error: <message>" and exits with status 1.
      return .failure([
        HCLDiagnostic(severity: .error, summary: "Error", detail: "\(error)")
      ])
    }
  }
}
