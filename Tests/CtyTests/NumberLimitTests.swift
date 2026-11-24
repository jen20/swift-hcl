import Cty
import Testing

@Suite struct NumberLimitTests {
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
