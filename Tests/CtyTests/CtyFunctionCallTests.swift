// Tests of CtyFunction calls. The messages are those that go-cty gives.

import Cty
import Testing

private typealias Parameter = CtyFunction.Parameter

/// A function that joins its string arguments: one positional parameter
/// and a variadic one.
private let join = CtyFunction(
  description: "join",
  parameters: [Parameter(name: "first", type: .string)],
  variadicParameter: Parameter(name: "rest", type: .string),
  returning: .string,
  implementation: { args, _ in .string(args.map(\.stringValue).joined()) })

/// The index of the argument that an argument error names, or nil.
private func argumentIndex(_ body: () throws -> CtyValue) -> Int? {
  do {
    _ = try body()
    return nil
  } catch let error as CtyFunction.ArgumentError {
    return error.index
  } catch {
    return nil
  }
}

@Suite struct CtyFunctionCallTests {
  @Test func callsTheImplementation() throws {
    let got = try join.call([.string("a"), .string("b"), .string("c")])
    #expect(got == .string("abc"))
    #expect(try join(.string("x")) == .string("x"))
  }

  @Test func returnTypeForTypes() throws {
    #expect(try join.returnType(for: [.string, .string]) == .string)
    #expect(throws: CtyFunction.ArgumentError.self) { try join.returnType(for: [.number, .bool]) }
  }

  @Test func wrongNumberOfArguments() {
    let fixed = CtyFunction(
      parameters: [Parameter(type: .string)], returning: .string,
      implementation: { args, _ in args[0] })
    #expect(throws: CtyError("wrong number of arguments (1 required; 2 given)")) {
      try fixed.call([.string("a"), .string("b")])
    }
    #expect(throws: CtyError("wrong number of arguments (at least 1 required; 0 given)")) {
      try join.call([])
    }
  }

  @Test func errorsNameTheArgument() throws {
    #expect(argumentIndex { try join.call([.null(.string)]) } == 0)
    #expect(argumentIndex { try join.call([.number(1)]) } == 0)
    #expect(argumentIndex { try join.call([.string("a"), .string("b"), .null(.string)]) } == 2)

    #expect(argumentIndex { try join.call([.string("a"), .null(.string), .string("b")]) } == 1)

    // A wrong type gives the same index as a null in the same place.
    #expect(argumentIndex { try join.call([.string("a"), .bool(true), .string("b")]) } == 1)
    #expect(argumentIndex { try join.call([.string("a"), .string("b"), .bool(true)]) } == 2)

    let error = try #require(throws: CtyFunction.ArgumentError.self) {
      try join.call([.null(.string)])
    }
    #expect(error.description == "argument 1: argument must not be null")
  }

  @Test func errorsOfTheImplementationPassThrough() {
    let failing = CtyFunction(
      parameters: [Parameter(type: .number)], returning: .number,
      implementation: { _, _ in throw CtyFunction.ArgumentError(index: 0, message: "too big") })
    let error = #expect(throws: CtyFunction.ArgumentError.self) { try failing.call([.number(9)]) }
    #expect(error?.index == 0)
    #expect(error?.description == "argument 1: too big")
  }

  @Test func nonConformingResultThrows() {
    let wrong = CtyFunction(returning: .string, implementation: { _, _ in .number(1) })
    let error = #expect(throws: CtyFunction.InvalidResultError.self) { try wrong.call([]) }
    #expect(error?.result == .number(1))
    #expect(error?.returnType == .string)
    #expect(
      error?.description
        == "the function returned a value of type number, but its return type is string")
  }

  @Test func marksMoveFromTheArgumentsToTheResult() throws {
    let got = try join.call([CtyValue.string("a").marked("x"), .string("b")])
    #expect(got == CtyValue.string("ab").marked("x"))

    // A deep mark is removed before the call and goes on the result.
    let length = CtyFunction(
      parameters: [Parameter(type: .list(.string))], returning: .number,
      implementation: { args, _ in
        #expect(!args[0].containsMarks)
        return args[0].length
      })
    let deep = try length.call([.list([CtyValue.string("a").marked("deep")])])
    #expect(deep == CtyValue.number(1).marked("deep"))
  }

  @Test func knownResultsAreRefined() throws {
    let refined = CtyFunction(
      parameters: [Parameter(type: .string, accepting: .unknown)],
      returning: .string,
      refineResult: { $0.excludeNull() },
      implementation: { args, _ in args[0] })
    #expect(try refined.call([.string("a")]) == .string("a"))
    #expect(try refined.call([.unknown(.string)]) == CtyValue.unknown(.string).refinedAsNotNull())
  }

  @Test func dynamicArgumentsGiveDynamicResult() throws {
    // The implementation is not called.
    let got = try join.call([.dynamic])
    #expect(got == .dynamic)
  }
}
