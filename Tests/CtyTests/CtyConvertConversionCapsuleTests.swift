import Cty
import TestSupport
import Testing

/// A boxed string, the native type of a capsule.
private final class StringBox: Sendable {
  let value: String

  init(_ value: String) {
    self.value = value
  }
}

/// A boxed int, the native type of a capsule.
private final class IntBox: Sendable {
  let value: Int

  init(_ value: Int) {
    self.value = value
  }
}

private let capTy = CtyType.capsule(
  "test thingy", StringBox.self,
  operations: CtyCapsuleOperations(
    describe: { "capTy(\(String(reflecting: ($0 as! StringBox).value)))" },
    rawEquals: { ($0 as! StringBox).value == ($1 as! StringBox).value },
    conversionFrom: { source in
      guard source == .string else { return nil }
      return { raw, _ in .string((raw as! StringBox).value) }
    },
    conversionTo: { target in
      guard target == .string else { return nil }
      return { value, _ in StringBox(value.stringValue) }
    }
  ))

private func capVal(_ string: String) -> CtyValue {
  .capsule(capTy, StringBox(string))
}

private let capIntTy = CtyType.capsule(
  "int test thingy", IntBox.self,
  operations: CtyCapsuleOperations(
    conversionFrom: { source in
      guard source == capTy else { return nil }
      return { raw, _ in capVal("\((raw as! IntBox).value)") }
    }
  ))

private func capIntVal(_ int: Int) -> CtyValue {
  .capsule(capIntTy, IntBox(int))
}

/// A case of TestConvertCapsuleType.
private struct CapsuleCase: Sendable, CustomTestStringConvertible {
  let from: CtyValue
  let to: CtyType
  let want: CtyValue?
  let wantError: String?

  init(from: CtyValue, to: CtyType, want: CtyValue? = nil, wantError: String? = nil) {
    self.from = from
    self.to = to
    self.want = want
    self.wantError = wantError
  }

  /// The ID of the case.
  var testDescription: String { "\(from.debugDescription) to \(to.debugDescription)" }
}

private let capsuleCases: [CapsuleCase] = [
  CapsuleCase(from: capVal("hello"), to: .string, want: .string("hello")),
  CapsuleCase(from: .string("hello"), to: capTy, want: capVal("hello")),
  CapsuleCase(from: .true, to: capTy, wantError: "test thingy required, but have bool"),
  CapsuleCase(from: capVal("hello"), to: .bool, wantError: "bool required, but have test thingy"),
  CapsuleCase(from: .unknown(capTy), to: .string, want: .unknown(.string)),
  CapsuleCase(from: .null(capTy), to: .string, want: .null(.string)),
  CapsuleCase(
    from: .unknown(.bool), to: capTy, wantError: "test thingy required, but have bool"),
  CapsuleCase(from: .null(.bool), to: capTy, wantError: "test thingy required, but have bool"),
  CapsuleCase(
    from: .unknown(capTy), to: .bool, wantError: "bool required, but have test thingy"),
  CapsuleCase(from: .null(capTy), to: .bool, wantError: "bool required, but have test thingy"),
  CapsuleCase(from: capIntVal(42), to: capTy, want: capVal("42")),
]

@Suite struct CtyConvertConversionCapsuleTests {
  @Test("TestConvertCapsuleType", arguments: capsuleCases)
  fileprivate func convertCapsuleType(_ test: CapsuleCase) {
    do {
      let got = try test.from.converted(to: test.to)
      if let wantError = test.wantError {
        Issue.record("conversion succeeded with \(got.debugDescription); want \(wantError)")
      } else {
        #expect(got == test.want!, "got \(got.debugDescription)")
      }
    } catch {
      #expect(errorText(error) == test.wantError)
    }
  }
}
