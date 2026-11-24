import Cty
import HCLExtensions
import TestSupport
import Testing

@Suite struct HCLTypeExprTypeTypeTests {
  @Test("TestTypeConstraintType") func typeConstraintType() {
    let tyVal1 = HCLTypeExpression.typeConstraintValue(.string)
    let tyVal2 = HCLTypeExpression.typeConstraintValue(.string)
    let tyVal3 = HCLTypeExpression.typeConstraintValue(.number)

    #expect(tyVal1 == tyVal2, "tyVal1 not equal to tyVal2")
    #expect(tyVal1 != tyVal3, "tyVal1 equal to tyVal3, but should not be")

    #expect(HCLTypeExpression.typeConstraint(from: tyVal1) == .string)
    #expect(HCLTypeExpression.typeConstraint(from: tyVal3) == .number)
  }

  // These cases call the convert function directly.
  // HCLTypeExprExtraTests.convertFromNativeSyntax calls it from the native
  // syntax. The cases cover each kind of success and failure, and the cty
  // convert tests cover the conversions.
  static let convertTests: [(CtyValue, CtyValue, CtyValue?, String)] = [
    (.string("hello"), HCLTypeExpression.typeConstraintValue(.string), .string("hello"), ""),
    (.true, HCLTypeExpression.typeConstraintValue(.string), .string("true"), ""),
    (.string("hello"), HCLTypeExpression.typeConstraintValue(.bool), nil, "a bool is required"),
    (.unknown(.bool), HCLTypeExpression.typeConstraintValue(.bool), .unknown(.bool), ""),
    (.dynamic, HCLTypeExpression.typeConstraintValue(.bool), .unknown(.bool), ""),
    (.null(.bool), HCLTypeExpression.typeConstraintValue(.bool), .null(.bool), ""),
    (.null(.dynamic), HCLTypeExpression.typeConstraintValue(.bool), .null(.bool), ""),
    (
      CtyValue.string("hello").marked(1), HCLTypeExpression.typeConstraintValue(.string),
      CtyValue.string("hello").marked(1), ""
    ),
  ]

  @Test("TestConvertFunc", arguments: convertTests)
  func convertFunc(value: CtyValue, type: CtyValue, want: CtyValue?, wantError: String) {
    do {
      let got = try CtyFunction.convert.call([value, type])
      #expect(wantError.isEmpty, "wrong error\ngot:  <nil>\nwant: \(wantError)")
      #expect(got == want, "wrong result\ngot:  \(got.debugDescription)")
    } catch {
      #expect(!wantError.isEmpty, "unexpected error\ngot:  \(error)\nwant: <nil>")
      if !wantError.isEmpty {
        #expect(errorText(error) == wantError, "wrong error")
      }
    }
  }
}
