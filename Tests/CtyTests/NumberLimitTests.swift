import Cty
import Testing

@Suite struct NumberLimitTests {
  // The quotient is larger than the largest number, so it is an infinity,
  // which has no integer.
  @Test func remainderOfAQuotientThatIsTooLarge() throws {
    let large = try CtyValue.number(parsing: "1e600000000")
    let small = try CtyValue.number(parsing: "1e-600000000")
    #expect(throws: CtyError.self) { try large.truncatingRemainder(dividingBy: small) }
  }

  // These reads must look at the exponent before they make the integer,
  // which has two billion bits.
  @Test func readsOfAVeryLargeNumber() throws {
    let large = try CtyValue.number(parsing: "1e600000000")
    #expect(large.intValue == nil)
    #expect(large.doubleValue == nil)
    #expect(try CtyValue.number(parsing: "-1e600000000").intValue == nil)
    #expect(CtyValue.number(Int.min).intValue == .min)
    #expect(CtyValue.number(Int.max).intValue == .max)
  }
}
