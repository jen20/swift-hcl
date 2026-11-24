// Tests of the constructors, null values, element iteration and reads of
// values. The expected behavior is that of go-cty.

import Cty
import Testing

@Suite struct ValueTests {
  @Test func boolValues() {
    #expect(CtyValue.bool(true) == .true)
    #expect(CtyValue.bool(false) == .false)
    #expect(CtyValue.true != .false)
    #expect(CtyValue.true.type == .bool)
    #expect(CtyValue.true.boolValue)
    #expect(!CtyValue.false.boolValue)
  }

  @Test func stringValues() {
    let value = CtyValue.string("hello")
    #expect(value.type == .string)
    #expect(value.stringValue == "hello")
    #expect(value == .string("hello"))
    #expect(value != .string("world"))
  }

  // cty.StringVal normalizes to NFC.
  @Test func stringsAreInNormalizationFormC() {
    let decomposed = "e\u{0301}"
    let value = CtyValue.string(decomposed)
    #expect(Array(value.stringValue.unicodeScalars) == ["\u{00E9}"])
    #expect(value == .string("\u{00E9}"))
    #expect(Array(CtyValue.normalizedString(decomposed).unicodeScalars) == ["\u{00E9}"])
    #expect(Array(CtyValue.normalizedString("\u{212B}").unicodeScalars) == ["\u{00C5}"])
  }

  @Test(arguments: [CtyType.string, .number, .bool, .dynamic])
  func nullValues(type: CtyType) {
    let value = CtyValue.null(type)
    #expect(value.type == type)
    #expect(value.isNull)
    #expect(value.isKnown)
    #expect(value == .null(type))
  }

  @Test func knownValues() {
    for value in [CtyValue.true, .zero, .string("x"), .positiveInfinity] {
      #expect(!value.isNull)
      #expect(value.isKnown)
    }
  }

  @Test func valuesOfDifferentTypesAreNotEqual() {
    #expect(CtyValue.null(.string) != .null(.number))
    #expect(CtyValue.string("1") != .number(1))
    #expect(CtyValue.null(.string) != .string(""))
    #expect(CtyValue.null(.bool) != .false)
  }
}
