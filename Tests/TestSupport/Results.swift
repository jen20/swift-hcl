import HCL

/// The result of work that throws diagnostics: its value, or no value and
/// the diagnostics.
///
/// It lets a test compare the value and the diagnostics separately.
public func result<Value>(
  _ work: @autoclosure () throws -> Value
) -> (value: Value?, diagnostics: HCLDiagnostics) {
  do {
    return (try work(), [])
  } catch let diagnostics as HCLDiagnostics {
    return (nil, diagnostics)
  } catch {
    preconditionFailure("not diagnostics: \(error)")
  }
}
