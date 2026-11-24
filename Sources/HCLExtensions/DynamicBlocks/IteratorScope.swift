import Cty
import HCL

/// The iterator variables of the dynamic blocks around a place in a body, by
/// name. It is empty where no dynamic block is around.
struct IteratorScope: Sendable {
  private var iterators: [String: CtyValue] = [:]

  static let empty = IteratorScope()

  var isEmpty: Bool { iterators.isEmpty }

  /// Whether the variable is an iterator of this scope.
  func contains(_ name: String) -> Bool {
    iterators[name] != nil
  }

  /// The scope inside one iteration of a dynamic block in this scope. The
  /// value of its iterator is an object with `key` and `value`. It hides an
  /// iterator with the same name.
  func adding(_ iteratorName: String, key: CtyValue, value: CtyValue) -> IteratorScope {
    var scope = self
    scope.iterators[iteratorName] = ["key": key, "value": value]
    return scope
  }

  /// A child of the base context with the iterator variables.
  func evaluationContext(_ base: HCLEvaluationContext?) -> HCLEvaluationContext {
    HCLEvaluationContext.child(of: base, variables: isEmpty ? nil : iterators)
  }
}
