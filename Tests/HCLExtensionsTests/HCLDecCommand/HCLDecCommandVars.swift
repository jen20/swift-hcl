// The arguments of the repeated --vars flag are an array of strings in
// HCLDecCommand.Options.

import Cty
import HCL

extension HCLDecCommand {
  /// The variables of a `--vars` argument that is a JSON object.
  static func parseVariablesArgument(
    _ source: String, index: Int, parser: inout HCLParser
  ) -> HCLResult<[String: CtyValue]?> {
    var (file, diagnostics) = parser.parse(
      source, filename: "<vars argument \(index)>", as: .json
    ).pair
    let (variables, bodyDiagnostics) = parseVariablesBody(file.body).pair
    diagnostics.append(contentsOf: bodyDiagnostics)
    return HCLResult(variables, diagnostics: diagnostics)
  }

  /// The variables of a `--vars` argument that is a file of HCL or, if
  /// its name ends in `.json`, JSON.
  static func parseVariablesFile(
    _ filename: String, parser: inout HCLParser
  ) -> HCLResult<[String: CtyValue]?> {
    var (file, diagnostics) =
      parser.parse(
        contentsOf: filename, as: filename.hasSuffix(".json") ? .json : .native
      ).pair
    guard let file else { return HCLResult(nil, diagnostics: diagnostics) }
    let (variables, bodyDiagnostics) = parseVariablesBody(file.body).pair
    diagnostics.append(contentsOf: bodyDiagnostics)
    return HCLResult(variables, diagnostics: diagnostics)
  }

  /// The values of the attributes of the body, evaluated with no context.
  static func parseVariablesBody(
    _ body: any HCLBody
  ) -> HCLResult<[String: CtyValue]?> {
    var (attributes, diagnostics) = body.attributesOnly().pair
    var variables: [String: CtyValue] = [:]
    // The names are sorted, so the order of evaluation is fixed.
    for (name, attribute) in attributes.sorted(by: { $0.key < $1.key }) {
      let (value, valueDiagnostics) = attribute.expression.evaluate().pair
      diagnostics.append(contentsOf: valueDiagnostics)
      variables[name] = value
    }
    return HCLResult(variables, diagnostics: diagnostics)
  }
}
