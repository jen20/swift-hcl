// Tests of the string functions: the errors, and the Unicode cases where
// the results can differ from those of go-cty. Each wanted result is from
// Go 1.27.

import Cty
import CtyStdlib
import Testing

private func strings(_ values: String...) throws -> CtyValue {
  try .list(values.map { .string($0) })
}

@Test func upperAndLowerUseTheSimpleCaseMapping() throws {
  #expect(
    try CtyFunction.upper(.string("straße ᾀ ᾳ ŉ ǰ ΐ ǆ ı i"))
      == .string("STRAßE ᾈ ᾼ ŉ ǰ ΐ Ǆ I I"))
  #expect(
    try CtyFunction.lower(.string("İSTANBUL ΣΑΣ ǅ ẞ \u{212A}")) == .string("istanbul σασ ǆ ß k"))
}

@Test func titleChangesOneLetterAfterEachSeparator() throws {
  #expect(
    try CtyFunction.title(.string("hello wörld ßtraße ǆa ﬄx 1abc a_b a-b \u{3000}x é"))
      == .string("Hello Wörld ßtraße ǅa ﬄx 1abc A_b A-B \u{3000}X É"))
}

@Test func strlenOfAnUnknownCountsAllButTheLastCharacterOfThePrefix() throws {
  #expect(
    try CtyFunction.stringLength(
      CtyValue.unknown(.string).refined {
        $0.excludeNull()
        $0.requirePrefix("ab")
      })
      == CtyValue.unknown(.number).refined {
        $0.excludeNull()
        $0.limitNumber(from: .inclusive(.number(1)))
      })
}

@Test func substrQuirks() throws {
  // A negative offset that stays negative starts at the start.
  #expect(try CtyFunction.substring(.string("hello"), .number(-20), .number(2)) == .string("he"))
  // A length of zero with a negative offset takes the rest of the string.
  #expect(try CtyFunction.substring(.string("hello"), .number(-2), .number(0)) == .string("lo"))
  #expect(
    errorMessage { try CtyFunction.substring(.string("hello"), .number(1.5), .number(2)) }
      == "value must be a whole number, between -9223372036854775808 and 9223372036854775807")
  #expect(
    errorMessage { try CtyFunction.substring(.string("hello"), .number(1), .number(0.5)) }
      == "value must be a whole number, between -9223372036854775808 and 9223372036854775807")
}

@Test func joinErrors() throws {
  #expect(errorMessage { try CtyFunction.join(.string(",")) } == "at least one list is required")
  #expect(
    errorMessage { try CtyFunction.join(.string(","), .list([.string("b"), .null(.string)])) }
      == "element 1 is null; cannot concatenate null values")
  #expect(
    errorMessage {
      try CtyFunction.join(.string(","), strings("a"), .list([.string("b"), .null(.string)]))
    } == "element 1 of list 2 is null; cannot concatenate null values")
  #expect(
    try CtyFunction.join(.string(","), .list([.string("a"), .unknown(.string)]))
      == CtyValue.unknown(.string).refinedAsNotNull())
}

@Test func sortUsesByteOrder() throws {
  #expect(
    try CtyFunction.sort(strings("b", "é", "Z", "a", "😸", "\u{FFFF}"))
      == strings("Z", "a", "b", "é", "\u{FFFF}", "😸"))
  #expect(
    errorMessage { try CtyFunction.sort(.list([.string("b"), .null(.string)])) }
      == "given list element 1 is null; a null string cannot be sorted")
}

@Test func split() throws {
  #expect(try CtyFunction.split(.string(","), .string("a,b,,c")) == strings("a", "b", "", "c"))
  #expect(try CtyFunction.split(.string(""), .string("noe\u{308}l")) == strings("n", "o", "ë", "l"))
  #expect(try CtyFunction.split(.string("\n"), .string("a\r\nb")) == strings("a\r", "b"))
  #expect(try CtyFunction.split(.string(""), .string("")) == .emptyList(of: .string))
}

@Test func chomp() throws {
  #expect(try CtyFunction.chomp(.string("a\n\r")) == .string("a"))
  #expect(try CtyFunction.chomp(.string("a\r\n\r\r\n\n")) == .string("a"))
  #expect(try CtyFunction.chomp(.string("a\r\nb\n")) == .string("a\r\nb"))
  #expect(try CtyFunction.chomp(.string("a")) == .string("a"))
}

@Test func indent() throws {
  #expect(try CtyFunction.indent(.number(2), .string("a\r\nb\nc")) == .string("a\r\n  b\n  c"))
  #expect(
    errorMessage { try CtyFunction.indent(.number(-1), .string("a\nb")) }
      == "the number of spaces must not be negative")
  #expect(
    errorMessage { try CtyFunction.indent(.number(1.5), .string("a")) }
      == "value must be a whole number, between -9223372036854775808 and 9223372036854775807")
}

@Test func trimFunctionsWorkOnBytesAndRunes() throws {
  #expect(try CtyFunction.trimSpace(.string("\u{3000} \t\n a b \u{85}\u{A0}")) == .string("a b"))
  #expect(try CtyFunction.trim(.string("e\u{301}\u{301}xe"), .string("e")) == .string("é\u{301}x"))
  #expect(
    try CtyFunction.trim(.string("¡¡¡Hello, Gophers!!!"), .string("!¡"))
      == .string("Hello, Gophers"))
  #expect(
    try CtyFunction.trimPrefix(.string("e\u{301}\u{301}x"), .string("é")) == .string("\u{301}x"))
  #expect(try CtyFunction.trimSuffix(.string("helloworld"), .string("world")) == .string("hello"))
  #expect(try CtyFunction.trimSuffix(.string("x\u{301}"), .string("\u{301}")) == .string("x"))
}
