// The case types and checks that the stdlib tests share. The case names
// are built from `debugDescription`, in the `%#v` form of Go's fmt.

import Cty
import TestSupport
import Testing

/// A case with one argument and a result.
struct Unary: Sendable, CustomTestStringConvertible {
  let input: CtyValue
  let want: CtyValue

  init(_ input: CtyValue, _ want: CtyValue) {
    self.input = input
    self.want = want
  }

  var testDescription: String { input.debugDescription }
}

/// A case with two arguments and a result.
struct Binary: Sendable, CustomTestStringConvertible {
  let a: CtyValue
  let b: CtyValue
  let want: CtyValue

  init(_ a: CtyValue, _ b: CtyValue, _ want: CtyValue) {
    self.a = a
    self.b = b
    self.want = want
  }

  /// The arguments as Go `%#v,%#v` prints them.
  var arguments: String { "\(a.debugDescription),\(b.debugDescription)" }

  var testDescription: String { arguments }
}

/// Checks a call that must succeed with the wanted value, by `==`, which is
/// raw equality.
func expectResult(
  _ want: CtyValue, sourceLocation: SourceLocation = #_sourceLocation,
  _ call: () throws -> CtyValue
) {
  do {
    let got = try call()
    #expect(
      got == want, "wrong result\ngot:  \(got.debugDescription)\nwant: \(want.debugDescription)",
      sourceLocation: sourceLocation)
  } catch {
    Issue.record(error, sourceLocation: sourceLocation)
  }
}

/// A case with variadic arguments and a result.
struct Variadic: Sendable, CustomTestStringConvertible {
  let values: [CtyValue]
  let want: CtyValue

  init(_ values: [CtyValue], _ want: CtyValue) {
    self.values = values
    self.want = want
  }

  /// The arguments as Go `%#v` prints a `[]cty.Value`.
  var listSyntax: String {
    "[]cty.Value{\(values.map(\.debugDescription).joined(separator: ", "))}"
  }

  var testDescription: String { listSyntax }
}

/// A case with two arguments, a result, and whether the call must fail.
struct BinaryOrError: Sendable, CustomTestStringConvertible {
  let a: CtyValue
  let b: CtyValue
  let want: CtyValue
  let fails: Bool

  init(_ a: CtyValue, _ b: CtyValue, _ want: CtyValue, _ fails: Bool) {
    self.a = a
    self.b = b
    self.want = want
    self.fails = fails
  }

  /// The arguments as Go `%#v, %#v` prints them.
  var arguments: String { "\(a.debugDescription), \(b.debugDescription)" }

  var testDescription: String { arguments }
}

/// A case with one argument, a result, and whether the call must fail.
struct UnaryOrError: Sendable, CustomTestStringConvertible {
  let input: CtyValue
  let want: CtyValue
  let fails: Bool

  init(_ input: CtyValue, _ want: CtyValue, _ fails: Bool) {
    self.input = input
    self.want = want
    self.fails = fails
  }

  var testDescription: String { input.debugDescription }
}

/// Checks a call that must fail if `fails`, or else give the wanted value.
func expectResultOrError(
  _ want: CtyValue, fails: Bool,
  sourceLocation: SourceLocation = #_sourceLocation, _ call: () throws -> CtyValue
) {
  if fails {
    #expect(throws: (any Error).self, "succeeded; want error", sourceLocation: sourceLocation) {
      try call()
    }
  } else {
    expectResult(want, sourceLocation: sourceLocation, call)
  }
}

/// A case with its case name.
struct NamedCase<Test: Sendable>: Sendable, CustomTestStringConvertible {
  let id: String
  let test: Test

  var testDescription: String { id }
}

/// The cases with their names: the prefix and
/// the name of each case, with `#01`, `#02` and so on added to a repeated
/// name.
func namedCases<Test: Sendable>(_ prefix: String, _ tests: [Test], name: (Test) -> String)
  -> [NamedCase<Test>]
{
  var seen: [String: Int] = [:]
  return tests.map { test in
    let base = name(test)
    let count = seen[base, default: 0]
    seen[base] = count + 1
    let suffix = count == 0 ? "" : "#" + (count < 10 ? "0" : "") + String(count)
    return NamedCase(id: prefix + base + suffix, test: test)
  }
}

/// The message of the error of a call, or `nil` if it succeeds.
func errorMessage(_ call: () throws -> CtyValue) -> String? {
  do {
    _ = try call()
    return nil
  } catch {
    return errorText(error)
  }
}

/// Checks a call that must fail with the given message, if it is not
/// `nil`, or else give the wanted value.
func expectResultOrMessage(
  _ want: CtyValue, error: String?,
  sourceLocation: SourceLocation = #_sourceLocation, _ call: () throws -> CtyValue
) {
  guard let error else {
    expectResult(want, sourceLocation: sourceLocation, call)
    return
  }
  let got = errorMessage(call)
  #expect(got == error, "wrong error", sourceLocation: sourceLocation)
}
