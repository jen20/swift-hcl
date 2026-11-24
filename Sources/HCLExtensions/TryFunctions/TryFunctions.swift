import Cty
import HCL

// The functions here take their arguments as expression closures, so they are
// useful only in an `HCLEvaluationContext`. Other systems that call cty
// functions are unlikely to support the custom decoding of arguments.

extension CtyFunction {
  /// A variadic function that evaluates its arguments in order, and returns
  /// the result of the first one that succeeds. It fails if none of them
  /// succeed, with an error that lists the diagnostics of each one.
  ///
  /// If the first argument without errors has unknown values in it, the
  /// result is `CtyValue.dynamic`: when its values become known, the
  /// argument can fail, or it can have a different type.
  ///
  /// The function works only in an `HCLEvaluationContext`.
  public static let `try` = CtyFunction(
    variadicParameter: CtyFunction.Parameter(
      name: "expressions", type: HCLCustomDecode.expressionClosureType),
    returning: { arguments in try evaluateFirstSuccess(arguments).type },
    implementation: { arguments, _ in try evaluateFirstSuccess(arguments) })

  /// A function that evaluates its argument, and returns whether it
  /// succeeds. The result is unknown if the value of the argument has
  /// unknown values in it, because the argument can still fail when they
  /// become known.
  ///
  /// The function works only in an `HCLEvaluationContext`.
  public static let can = CtyFunction(
    parameters: [
      CtyFunction.Parameter(name: "expression", type: HCLCustomDecode.expressionClosureType)
    ],
    returning: .bool,
    implementation: { arguments, _ in succeeds(arguments[0]) })

  private static func evaluateFirstSuccess(_ arguments: [CtyValue]) throws -> CtyValue {
    if arguments.isEmpty {
      throw CtyError("at least one argument is required")
    }

    // Collect the diagnostics of all of the arguments, to report them all
    // if none succeed, as hints to make at least one succeed.
    var diagnostics = HCLDiagnostics()
    for argument in arguments {
      guard let closure = HCLCustomDecode.expressionClosure(from: argument) else { continue }
      let (value, moreDiagnostics) = closure.value().pair
      diagnostics.append(contentsOf: moreDiagnostics)

      // An expression with an error always fails: a more refined value
      // does not remove the error.
      if moreDiagnostics.hasErrors {
        continue
      }

      // An unknown value can fail, or change its type, when it becomes
      // known: an operation on a dynamic value becomes invalid for the
      // known type, or an index into a collection fails for the known
      // collection. Either one could change which argument the result
      // comes from, so the result must be dynamic.
      if !value.isWhollyKnown {
        return .dynamic
      }

      // The diagnostics of the arguments before it do not matter.
      return value
    }

    // No argument succeeded, so there is at least one diagnostic. The
    // function can only throw an error, not diagnostics, so the message
    // lists them. The function call diagnostic of HCL wraps it.
    var message = "no expression succeeded:\n"
    for diagnostic in diagnostics {
      if let subject = diagnostic.subject {
        message += "- \(diagnostic.summary) (at \(subject))\n  \(diagnostic.detail)\n"
      } else {
        message += "- \(diagnostic.summary)\n  \(diagnostic.detail)\n"
      }
    }
    message += "\nAt least one expression must produce a successful result"
    throw CtyError(message)
  }

  private static func succeeds(_ argument: CtyValue) -> CtyValue {
    guard let closure = HCLCustomDecode.expressionClosure(from: argument) else { return .false }
    let (value, diagnostics) = closure.value().pair
    if diagnostics.hasErrors {
      return .false
    }
    // An unknown value can still fail when it becomes known, for example
    // an index into a collection.
    if !value.isWhollyKnown {
      return .unknown(.bool)
    }
    return .true
  }
}
