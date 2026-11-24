// Conversion of values nested deeper than a recursive walk can
// handle.

import Cty
import TestSupport
import Testing

private let depth = 100_000

/// The type nested in `depth` levels of `wrap`.
private func nestedType(_ inner: CtyType, _ wrap: (CtyType) -> CtyType) -> CtyType {
  var type = inner
  for _ in 0..<depth { type = wrap(type) }
  return type
}

/// The value nested in `depth` levels of `wrap`.
private func nestedValue(_ inner: CtyValue, _ wrap: (CtyValue) throws -> CtyValue) rethrows
  -> CtyValue
{
  var value = inner
  for _ in 0..<depth { value = try wrap(value) }
  return value
}

@Suite struct CtyConvertDeepTests {
  @Test func convertsADeeplyNestedList() throws {
    let value = try nestedValue(.number(42)) { try .list([$0]) }
    let got = try value.converted(to: nestedType(.string, CtyType.list))
    #expect(try got == nestedValue(.string("42")) { try .list([$0]) })
  }

  @Test func convertsADeeplyNestedObject() throws {
    let value = nestedValue(.true) { .object(["a": $0, "b": .string("x")]) }
    let type = nestedType(.string) { .object(["a": $0]) }
    let got = try value.converted(to: type)
    #expect(got == nestedValue(.string("true")) { .object(["a": $0]) })
  }

  @Test func convertsADeeplyNestedTuple() throws {
    let value = nestedValue(.number(1)) { .tuple([$0, .number(2)]) }
    let type = nestedType(.string) { .tuple([$0, .number]) }
    let got = try value.converted(to: type)
    #expect(got == nestedValue(.string("1")) { .tuple([$0, .number(2)]) })
  }

  @Test func convertsADeeplyNestedMarkedValue() throws {
    let value = try nestedValue(.number(1).marked("inner")) { try .list([$0]).marked("outer") }
    let got = try value.converted(to: nestedType(.string, CtyType.list))
    #expect(
      try got == nestedValue(.string("1").marked("inner")) { try .list([$0]).marked("outer") })
  }

  @Test func convertsADeeplyNestedUnknownType() throws {
    let value = CtyValue.unknown(nestedType(.number, CtyType.list))
    let got = try value.converted(to: nestedType(.dynamic, CtyType.list))
    // The dynamic element type takes the type of the source. The result
    // has refinements of its length, so compare only the type.
    #expect(!got.isKnown)
    #expect(got.type == nestedType(.number, CtyType.list))
  }

  @Test func reportsAnErrorDeepInAValue() throws {
    let value = try nestedValue(.string("x")) { try .list([$0]) }
    #expect {
      try value.converted(to: nestedType(.number, CtyType.list))
    } throws: { error in
      guard let pathError = error as? CtyPathError else { return false }
      return pathError.path.count == depth && pathError.message == "a number is required"
    }
  }

  @Test func describesADeepMismatch() throws {
    let value = try nestedValue(.number(1)) { try .list([$0]) }
    #expect {
      try value.converted(to: nestedType(.bool, CtyType.list))
    } throws: { error in
      let prefix = "incorrect list element type: "
      let message = errorText(error)
      return message.count == prefix.count * depth + "bool required, but have number".count
        && message.hasPrefix(prefix) && message.hasSuffix("bool required, but have number")
    }
  }

  @Test func findsADeepConversion() {
    let source = nestedType(.number) { .object(["a": $0]) }
    let target = nestedType(.string) { .object(["a": $0]) }
    #expect(CtyConversion(from: source, to: target) != nil)
    #expect(CtyConversion(from: target, to: source) == nil)
    #expect(CtyConversion(from: target, to: source, allowing: .valueDependent) != nil)
  }
}
