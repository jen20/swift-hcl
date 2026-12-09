import Cty
import CtyStdlib

extension HCLDecCommand {
  /// The functions that the expressions of a spec file can call.
  static let specFunctions: [String: CtyFunction] = [
    "abs": CtyFunction.absolute,
    "coalesce": CtyFunction.coalesce,
    "concat": CtyFunction.concat,
    "hasindex": CtyFunction.hasIndex,
    "int": CtyFunction.int,
    "jsondecode": CtyFunction.jsonDecode,
    "jsonencode": CtyFunction.jsonEncode,
    "length": CtyFunction.length,
    "lower": CtyFunction.lower,
    "max": CtyFunction.max,
    "min": CtyFunction.min,
    "reverse": CtyFunction.reverse,
    "strlen": CtyFunction.stringLength,
    "substr": CtyFunction.substring,
    "upper": CtyFunction.upper,
  ]
}
