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
    (CtyValue.number(1).marked("m"), "number is required, but the value has marks"),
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

  @Test func subscripts() throws {
    let value = CtyValue.object([
      "ports": try .list([80, 443]), "tags": try .map(["a": "x"]), "pair": .tuple(["p", 1]),
    ])
    #expect(value["ports"]?[1] == 443)
    #expect(value["ports"]?[2] == nil)
    #expect(value["ports"]?[-1] == nil)
    #expect(value["tags"]?["a"] == "x")
    #expect(value["tags"]?["b"] == nil)
    #expect(value["pair"]?[0] == "p")
    #expect(value["other"] == nil)
    #expect(value[0] == nil)
    #expect(CtyValue.null(value.type)["ports"] == nil)
    #expect(CtyValue.unknown(value.type)["ports"] == .unknown(.list(.number)))
    #expect(CtyValue.dynamic["ports"] == .dynamic)
    #expect(value.marked("m")["pair"]?[1] == CtyValue.number(1).marked("m"))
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

  @Test(arguments: [
    CtyType.string, .dynamic, .list(.set(.map(.bool))), .tuple([.string, .number]), .emptyObject,
    .object(["a": .string, "b": .list(.number)], optional: ["b"]),
  ])
  func typesAreCodable(type: CtyType) throws {
    let data = try JSONEncoder().encode([type])
    #expect(try JSONDecoder().decode([CtyType].self, from: data) == [type])
    #expect(try CtyType(json: JSONEncoder().encode(type)) == type)
    #expect(try JSONDecoder().decode(CtyType.self, from: Data(type.jsonEncoded())) == type)
  }

  @Test func typeThatIsNotCodableThrows() {
    #expect(throws: EncodingError.self) {
      try JSONEncoder().encode([CtyType.capsule("c", Int.self)])
    }
    for text in [#"["list"]"#, #"["object",{},["a"]]"#, #""text""#, #"["list","bool","bool"]"#] {
      #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(CtyType.self, from: Data(text.utf8))
      }
    }
  }
}

@Test func equalValuesHaveEqualHashes() throws {
  let values: Set<CtyValue> = [
    .number(0.1), try .number(parsing: "0.1"), "a", try .list(["a"]), .tuple(["a"]),
    .unknown(.string), .null(.string), CtyValue.string("a").marked("m"),
  ]
  #expect(values.count == 7)
  #expect(values.contains(try .list(["a"])))
  #expect(Set<CtyPath>([.attribute("a"), .index(0), .attribute("a")]).count == 2)
}

@Test func equalNumbersOfDifferentPrecisionHaveEqualHashes() throws {
  for text in ["0.12345678905", "1606938044258990275541962092341162602522202993782792835301376"] {
    let long = try CtyValue.number(parsing: text)
    let short = try CtyValue.number(parsing: text, precision: 53)
    #expect(long == short)
    #expect(long.hashValue == short.hashValue)
  }
}

@Test func negativeZeroHasTheHashOfZero() throws {
  let negative = try CtyValue.number(parsing: "-0")
  let zero = try CtyValue.number(parsing: "0")
  #expect(negative == zero)
  #expect(negative.hashValue == zero.hashValue)
}
