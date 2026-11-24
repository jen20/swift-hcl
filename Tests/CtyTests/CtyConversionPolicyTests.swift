// The policy that says which conversions a choice between types can use.

import Cty
import Testing

@Suite struct CtyConversionPolicyTests {
  @Test func guaranteedConversion() throws {
    let conversion = try #require(CtyConversion(from: .number, to: .string))
    #expect(try conversion(8080) == "8080")
    #expect(CtyConversion(from: .number, to: .string, allowing: .valueDependent) != nil)
  }

  @Test func valueDependentConversion() throws {
    #expect(CtyConversion(from: .string, to: .number) == nil)
    #expect(CtyConversion(from: .string, to: .number, allowing: .guaranteed) == nil)

    let conversion = try #require(
      CtyConversion(from: .string, to: .number, allowing: .valueDependent))
    #expect(try conversion("8080") == 8080)
    #expect(throws: (any Error).self) { try conversion("http") }
  }

  @Test func unification() throws {
    #expect(CtyType.unified([.number, .string])?.type == .string)
    #expect(CtyType.unified([.number, .string], allowing: .valueDependent)?.type == .string)

    // No type takes every value of both, but some strings are numbers.
    let types: [CtyType] = [.list(.number), .set(.string)]
    #expect(CtyType.unified(types) == nil)
    let (type, conversions) = try #require(CtyType.unified(types, allowing: .valueDependent))
    #expect(type == .list(.number))
    #expect(conversions[0] == nil)
    let conversion = try #require(conversions[1])
    #expect(try conversion(.set(["8080"])) == .list([8080]))
    #expect(throws: (any Error).self) { try conversion(.set(["http"])) }
  }
}
