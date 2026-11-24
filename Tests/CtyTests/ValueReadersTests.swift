import Cty
import Foundation
import Testing

@Suite struct ValueReadersTests {
  @Test func readsContent() throws {
    #expect(try CtyValue.string("a").asString() == "a")
    #expect(try CtyValue.true.asBool())
    #expect(try CtyValue.number(80).asInt() == 80)
    #expect(try CtyValue.number(parsing: "0.1").asDouble() == 0.1)
    #expect(try CtyValue.number(1.5).asDecimal() == 1.5)
  }

  @Test(arguments: [
    (CtyValue.string("80"), "number is required, but the value is string"),
    (.null(.number), "number is required, but the value is null"),
    (.unknown(.number), "number is required, but the value is unknown"),
    (.dynamic, "number is required, but the value is unknown"),
  ])
  func wrongContentThrows(value: CtyValue, message: String) {
    #expect(throws: CtyError(message)) { try value.asInt() }
    #expect(throws: CtyError(message)) { try value.asDouble() }
    #expect(throws: CtyError(message)) { try value.asDecimal() }
  }

  @Test func numberOutOfRangeThrows() throws {
    #expect(throws: CtyError.self) { try CtyValue.number(1.5).asInt() }
    #expect(throws: CtyError.self) { try CtyValue.number(parsing: "1e400").asDouble() }
    #expect(throws: CtyError.self) { try CtyValue.positiveInfinity.asDecimal() }
    #expect(try CtyValue.positiveInfinity.asDouble() == .infinity)
  }

  @Test func numbersThatCanBeNaN() {
    #expect(CtyValue.number(exactly: Double.nan) == nil)
    #expect(CtyValue.number(exactly: 1.5) == .number(1.5))
    #expect(CtyValue.number(exactly: Decimal.nan) == nil)
  }

  @Test func numberWithAPrecision() throws {
    #expect(try CtyValue.number(parsing: "1.00000001", precision: 8) == 1)
    #expect(try CtyValue.number(parsing: "1.00000001") != 1)
  }
}
