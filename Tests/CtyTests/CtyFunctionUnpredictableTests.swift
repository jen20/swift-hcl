import Cty
import Testing

@Suite struct CtyFunctionUnpredictableTests {
  static let f = CtyFunction(
    parameters: [.init(name: "fixed", type: .bool)],
    variadicParameter: .init(name: "variadic", type: .string),
    returning: { args in args.count == 1 ? .bool : .string },
    implementation: { _, returnType in .null(returnType) })

  static let uf = f.returningUnknown()

  @Test("TestUnpredictable")
  func predictable() throws {
    let got = try Self.f.call([.true])
    #expect(got == .null(.bool))
  }

  @Test("TestUnpredictable/argument type error")
  func argumentTypeError() {
    #expect(throws: (any Error).self) { try Self.uf.call([.string("hello")]) }
  }

  @Test("TestUnpredictable/type check 1")
  func typeCheck1() throws {
    let got = try Self.uf.returnType(forValues: [.true])
    #expect(got == .bool)
  }

  @Test("TestUnpredictable/type check 2")
  func typeCheck2() throws {
    let got = try Self.uf.returnType(forValues: [.true, .string("hello")])
    #expect(got == .string)
  }

  @Test("TestUnpredictable/call")
  func call() throws {
    let got = try Self.uf.call([.true])
    #expect(got == .unknown(.bool))
  }
}
