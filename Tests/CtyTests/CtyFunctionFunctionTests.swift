import Cty
import TestSupport
import Testing

private typealias Parameter = CtyFunction.Parameter

@Sendable private func stubType(_: [CtyValue]) throws -> CtyType {
  throw CtyError("should not be called")
}

@Sendable private func stubImpl(_: [CtyValue], _: CtyType) throws -> CtyValue {
  throw CtyError("should not be called")
}

/// The type function of the two marks cases: it fails if an argument
/// still has marks.
@Sendable private func failOnMarks(_ args: [CtyValue]) throws -> CtyType {
  for (i, arg) in args.enumerated() where arg.containsMarks {
    throw CtyError("arg \(i) \(goText(arg)) contains marks")
  }
  return .number
}

@Suite struct CtyFunctionFunctionTests {
  // Each case: the function, the arguments, and the return type, or nil
  // for an error.
  static let returnTypeCases: [(CtyFunction, [CtyValue], CtyType?)] = try! [
    (
      CtyFunction(
        parameters: [], returning: .number, implementation: stubImpl),
      [], .number
    ),
    (
      CtyFunction(
        parameters: [], returning: .number, implementation: stubImpl),
      [.number(2)], nil
    ),
    (
      CtyFunction(
        parameters: [], returning: .number, implementation: stubImpl),
      [.unknown(.number)], nil
    ),
    (
      CtyFunction(
        parameters: [Parameter(type: .number)], returning: .number,
        implementation: stubImpl),
      [.number(2)], .number
    ),
    (
      CtyFunction(
        parameters: [Parameter(type: .number)], returning: .number,
        implementation: stubImpl),
      [.unknown(.number)], .number
    ),
    (
      CtyFunction(
        parameters: [Parameter(type: .number)], returning: .number,
        implementation: stubImpl),
      [.dynamic], .dynamic
    ),
    (
      CtyFunction(
        parameters: [Parameter(type: .number, accepting: .dynamicType)],
        returning: .number, implementation: stubImpl),
      [.dynamic], .number
    ),
    (
      CtyFunction(
        parameters: [Parameter(type: .number, accepting: .dynamicType)],
        returning: .number, implementation: stubImpl),
      [.unknown(.string)], nil
    ),
    (
      CtyFunction(
        parameters: [Parameter(type: .number, accepting: .dynamicType)],
        returning: .number, implementation: stubImpl),
      [.string("hello")], nil
    ),
    (
      CtyFunction(
        parameters: [Parameter(type: .list(.dynamic))], returning: failOnMarks,
        implementation: stubImpl),
      [.list([CtyValue.string("ok").marked("marked")])], .number
    ),
    (
      CtyFunction(
        parameters: [Parameter(type: .list(.string))],
        variadicParameter: Parameter(type: .list(.string)), returning: failOnMarks,
        implementation: stubImpl),
      [.list([.string("one")]), .list([CtyValue.string("two").marked("marked")])], .number
    ),
  ]

  @Test("TestReturnTypeForValues", arguments: returnTypeCases.indices)
  func returnTypeForValues(index: Int) {
    let (function, args, wantType) = Self.returnTypeCases[index]
    let result = Result { try function.returnType(forValues: args) }
    switch (result, wantType) {
    case (.success(let got), nil):
      Issue.record("succeeded with \(got.debugDescription); want error")
    case (.success(let got), let want?):
      #expect(got == want)
    case (.failure(let error), let want?):
      Issue.record("unexpected error \(error); want \(want.debugDescription)")
    case (.failure, nil):
      break
    }
  }

  @Test func descriptionsCanChange() {
    let old = CtyFunction(
      description: "old func",
      parameters: [Parameter(name: "a", description: "old a", type: .dynamic)],
      variadicParameter: Parameter(name: "b", description: "old b", type: .dynamic),
      returning: stubType, implementation: stubImpl)
    var new = old
    new.description = "new func"
    new.parameters[0].description = "new a"
    new.variadicParameter?.description = "new b"

    // The original function does not change.
    #expect(old.description == "old func")
    #expect(old.parameters.map(\.description) == ["old a"])
    #expect(old.variadicParameter?.description == "old b")

    #expect(new.description == "new func")
    #expect(new.parameters.map(\.description) == ["new a"])
    #expect(new.variadicParameter?.description == "new b")
  }

  @Test("TestFunctionCallWithUnknownVals/params")
  func callWithUnknownValsParams() throws {
    let f = CtyFunction(
      parameters: [Parameter(name: "foo", type: .string), Parameter(name: "bar", type: .string)],
      returning: .string, implementation: stubImpl)
    let marks = CtyValueMarks("special", "extra")
    let unknownWithMarks = CtyValue.unknown(.string).withMarks(marks)
    let knownWithMarks = CtyValue.string("ok").withMarks(marks)
    let got = try f.call([unknownWithMarks, knownWithMarks])
    #expect(got.marks == marks)
  }

  @Test("TestFunctionCallWithUnknownVals/params-partial-marks")
  func callWithUnknownValsPartialMarks() throws {
    let f = CtyFunction(
      parameters: [
        Parameter(name: "foo", type: .string),
        // The early unknown result cannot have the marks of an argument
        // whose parameter allows marks.
        Parameter(name: "bar", type: .string, accepting: .marks),
      ],
      returning: .string, implementation: stubImpl)
    let marks = CtyValueMarks("special")
    let unknownWithMarks = CtyValue.unknown(.string).withMarks(marks)
    let knownWithMarks = CtyValue.string("ok").marked("allow_marked")
    let got = try f.call([unknownWithMarks, knownWithMarks])
    #expect(got.marks == marks)
  }

  @Test("TestFunctionCallWithUnknownVals/varparam")
  func callWithUnknownValsVarparam() throws {
    let f = CtyFunction(
      variadicParameter: Parameter(name: "foo", type: .string),
      returning: .string, implementation: stubImpl)
    let marks = CtyValueMarks("special", "extra")
    let unknownWithMarks = CtyValue.unknown(.string).withMarks(marks)
    let got = try f.call([unknownWithMarks])
    #expect(got.marks == marks)
  }

  @Test("TestFunctionCallWithUnknownVals/refined-marked")
  func callWithUnknownValsRefinedMarked() throws {
    let f = CtyFunction(
      parameters: [
        Parameter(name: "first", type: .string),
        Parameter(name: "second", type: .string, accepting: [.unknown, .marks]),
      ],
      returning: .string,
      refineResult: { $0.excludeNull() },
      implementation: stubImpl)
    let got = try f.call([
      CtyValue.unknown(.string).marked("first"), CtyValue.unknown(.string).marked("second"),
    ])
    // The second parameter allows marks, so the unknown result has only
    // the first mark.
    #expect(got == CtyValue.unknown(.string).refinedAsNotNull().marked("first"))
  }

  @Test("TestFunctionCallWithUnknownVals/marked-dynamic-not-refined")
  func callWithUnknownValsMarkedDynamic() throws {
    let f = CtyFunction(
      parameters: [
        Parameter(name: "first", type: .string),
        Parameter(name: "second", type: .string, accepting: [.unknown, .marks]),
      ],
      // Not called with known arguments, so a static dynamic type is OK.
      returning: .dynamic,
      refineResult: { $0.excludeNull() },
      implementation: stubImpl)
    let got = try f.call([CtyValue.dynamic.marked("first"), CtyValue.dynamic.marked("second")])
    // Only the first mark, and no refinement, because the type is not
    // known.
    #expect(got == CtyValue.dynamic.marked("first"))
  }

  @Test func allowedMarksReachTheTypeFunctionAndTheImplementation() throws {
    let f = CtyFunction(
      parameters: [Parameter(name: "list", type: .list(.string), accepting: .marks)],
      returning: { args in
        // As in go-cty, the type function sees all the marks.
        #expect(args[0].isMarked)
        return args[0].type
      },
      implementation: { args, _ in
        let (list, marks) = args[0].unmarked()
        return try CtyValue.list(Array(list.arrayValue.reversed())).withMarks(marks)
      })
    let got = try f.call([
      CtyValue.list([.string("a").marked("inner"), .string("b")]).marked("outer")
    ])
    #expect(try got == CtyValue.list([.string("b"), .string("a").marked("inner")]).marked("outer"))
  }

  @Test func allowedMarksAreNotOnAnEarlyUnknownResult() throws {
    let f = CtyFunction(
      parameters: [Parameter(name: "list", type: .list(.string), accepting: .marks)],
      returning: .list(.string),
      implementation: stubImpl)
    // go-cty returns the unknown result before the implementation can
    // move the marks.
    let got = try f.call([CtyValue.unknown(.list(.string)).marked("outer")])
    #expect(got == CtyValue.unknown(.list(.string)))
  }
}
