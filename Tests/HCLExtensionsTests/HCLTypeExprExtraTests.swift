// The diagnostics of type expressions, the convert function
// called from the native syntax, and type expressions nested deeper than a
// recursive walk can handle. The expected diagnostics are those
// of Go HCL at the pinned version.

import Cty
import Foundation
import HCL
import HCLExtensions
import TestSupport
import Testing

private func parse(_ source: String) -> any HCLExpression {
  let (expression, diagnostics) = HCLSyntax.parseExpression(
    Array(source.utf8), filename: "t.hcl", start: HCLPosition(line: 1, column: 1, byte: 0)
  ).pair
  #expect(!diagnostics.hasErrors, "failed to parse: \(diagnostics)")
  return expression
}

/// The diagnostics in the format of the expected values.
private func describe(_ diagnostics: HCLDiagnostics, context: Bool = true) -> [String] {
  diagnostics.map { diagnostic in
    var text = "\(diagnostic.summary) | \(diagnostic.detail) | "
    text += diagnostic.subject.map { "\($0)" } ?? "<nil>"
    if context {
      text += " | " + (diagnostic.context.map { "\($0)" } ?? "<nil>")
    }
    return text
  }
}

private let invalid = "Invalid type specification"

@Suite struct HCLTypeExprExtraTests {
  // (source, with defaults, type string, has defaults, diagnostics)
  static let diagnosticTests: [(String, Bool, String, Bool, [String])] = [
    (
      "list(string, number, bool)", false, "any", false,
      [
        "\(invalid) | The list type constructor requires one argument specifying the element type. | t.hcl:1,14-26 | t.hcl:1,5-27"
      ]
    ),
    (
      "list()", true, "any", false,
      [
        "\(invalid) | The list type constructor requires one argument specifying the element type. | t.hcl:1,5-7 | t.hcl:1,5-7"
      ]
    ),
    (
      "object({a=optional(string, 1, 2)})", false, "object({a=string})", false,
      [
        "\(invalid) | Optional attribute modifier is only for type constraints, not for exact types. | t.hcl:1,11-19 | t.hcl:1,11-33"
      ]
    ),
    (
      "object({a=optional(string, 1, 2)})", true, "object({a=string})", false,
      [
        "\(invalid) | Optional attribute modifier expects at most two arguments: the attribute type, and a default value. | t.hcl:1,19-33 | t.hcl:1,11-33"
      ]
    ),
    (
      #"object({a=optional(number, "x")})"#, true, "object({a=number})", false,
      [
        "Invalid default value for optional attribute | This default value is not compatible with the attribute's type constraint: a number is required. | t.hcl:1,28-31 | <nil>"
      ]
    ),
    (
      "object({a=optional(number, nope)})", true, "object({a=number})", false,
      ["Variables not allowed | Variables may not be used here. | t.hcl:1,28-32 | <nil>"]
    ),
    (
      #"object({"a"=string, a=number, a=bool})"#, false, "object({a=number})", false,
      [
        "\(invalid) | Object constructor map keys must be attribute names. | t.hcl:1,9-12 | t.hcl:1,1-39",
        "\(invalid) | Object constructor map keys must be unique. | t.hcl:1,31-32 | t.hcl:1,1-39",
      ]
    ),
    (
      "object(string)", true, "any", false,
      [
        "\(invalid) | Object type constructor requires a map whose keys are attribute names and whose values are the corresponding attribute types. | t.hcl:1,8-14 | t.hcl:1,1-15"
      ]
    ),
    (
      "tuple([nope])", true, "tuple([any])", false,
      [
        #"Invalid type specification | The keyword "nope" is not a valid type specification. | t.hcl:1,8-12 | <nil>"#
      ]
    ),
    (
      "optional(string)", true, "any", false,
      [
        #"Invalid type specification | Keyword "optional" is valid only as a modifier for object type attributes. | t.hcl:1,1-9 | <nil>"#
      ]
    ),
    (
      #"list("string")"#, false, "list(any)", false,
      [
        "\(invalid) | A type specification is either a primitive type keyword (bool, number, string) or a complex type constructor call, like list(string). | t.hcl:1,6-14 | <nil>"
      ]
    ),
    ("object({a=optional(string)})", true, "object({a=string})", false, []),
    (
      "object({a=optional(object({b=optional(list(number), [1])}))})", false,
      "object({a=object({b=list(number)})})", false,
      [
        "\(invalid) | Optional attribute modifier is only for type constraints, not for exact types. | t.hcl:1,11-19 | t.hcl:1,11-60",
        "\(invalid) | Optional attribute modifier is only for type constraints, not for exact types. | t.hcl:1,30-38 | t.hcl:1,30-57",
      ]
    ),
    (
      "object({a=optional(object({b=optional(list(number), [1])}))})", true,
      "object({a=object({b=list(number)})})", true, []
    ),
  ]

  @Test(arguments: diagnosticTests)
  func diagnostics(
    source: String, withDefaults: Bool, want: String, wantDefaults: Bool, wantDiagnostics: [String]
  ) {
    let expression = parse(source)
    let (constraint, diagnostics) =
      (withDefaults
      ? HCLTypeExpression.typeConstraintAndDefaults(expression)
      : HCLTypeExpression.type(expression).map { HCLTypeExpression.Constraint(type: $0) }).pair
    #expect(HCLTypeExpression.typeString(constraint.type) == want)
    #expect((constraint.defaults != nil) == wantDefaults)
    #expect(describe(diagnostics) == wantDiagnostics)
  }

  static let convertTests: [(String, CtyValue, [String])] = try! [
    (#"convert(["hello"], list(string))"#, .list([.string("hello")]), []),
    (
      #"convert("a", bool)"#, .dynamic,
      [
        #"Invalid function argument | Invalid value for "value" parameter: a bool is required. | t.hcl:1,10-11"#
      ]
    ),
    (
      #"convert("a", nope)"#, .dynamic,
      [
        #"Invalid type specification | The keyword "nope" is not a valid type specification. | t.hcl:1,14-18"#
      ]
    ),
    (
      "convert({a=1}, object({a=string,b=optional(number)}))", .dynamic,
      [
        #"Invalid function argument | Invalid value for "value" parameter: attribute "b" is required. | t.hcl:1,9-10"#
      ]
    ),
  ]

  /// The convert function, called from the native syntax, which decodes
  /// its second argument as a type expression.
  @Test(arguments: convertTests)
  func convertFromNativeSyntax(source: String, want: CtyValue, wantDiagnostics: [String]) {
    let context = HCLEvaluationContext(functions: ["convert": CtyFunction.convert])
    let (got, diagnostics) = parse(source).evaluate(in: context).pair
    #expect(got == want, "wrong result\ngot:  \(got.debugDescription)")
    #expect(describe(diagnostics, context: false) == wantDiagnostics)
  }

  @Test func typeConstraintValueDescription() {
    #expect(
      HCLTypeExpression.typeConstraintValue(.list(.string)).description
        == "type(list(string))")
    #expect(HCLTypeExpression.typeConstraintType.description == "type constraint")
  }

  @Test func defaultsEquality() {
    typealias Defaults = HCLTypeExpression.Defaults
    let object = CtyType.object(["a": .number], optional: ["a"])
    let a = Defaults(
      type: .list(object),
      children: [.element: Defaults(type: object, defaultValues: ["a": .number(1)])])
    let b = Defaults(
      type: .list(object),
      children: [.element: Defaults(type: object, defaultValues: ["a": .number(1)])])
    let c = Defaults(
      type: .list(object),
      children: [.element: Defaults(type: object, defaultValues: ["a": .number(2)])])
    let d = Defaults(
      type: .set(object),
      children: [.element: Defaults(type: object, defaultValues: ["a": .number(1)])])
    let e = Defaults(
      type: .list(object),
      children: [.attribute("x"): Defaults(type: object, defaultValues: ["a": .number(1)])]
    )
    #expect(a == b)
    #expect(a != c)
    #expect(a != d)
    #expect(a != e)
    #expect(a != Defaults(type: .list(object)))
  }

  /// A marked value keeps its marks, and its elements get their defaults.
  @Test func applyToMarkedValue() throws {
    let object = CtyType.object(["a": .number], optional: ["a"])
    let defaults = HCLTypeExpression.Defaults(
      type: .list(object),
      children: [
        .element: HCLTypeExpression.Defaults(type: object, defaultValues: ["a": .number(1)])
      ])
    let value = try CtyValue.list([.object(["a": .null(.number)])]).marked("secret")
    let want = try CtyValue.list([.object(["a": .number(1)])]).marked("secret")
    #expect(defaults.applied(to: value) == want)
  }

  /// `list(list(...object({a = optional(number, 1)})...))`, nested
  /// `depth` lists deep.
  static func deepSource(_ depth: Int) -> String {
    String(repeating: "list(", count: depth) + "object({a = optional(number, 1)})"
      + String(repeating: ")", count: depth)
  }

  /// Reads, prints and releases type expressions and defaults nested
  /// deeper than a recursive walk can handle.
  @Test func deeplyNested() {
    let depth = 100_000
    let expression = parse(Self.deepSource(depth))
    let (decoded, diagnostics) = HCLTypeExpression.typeConstraintAndDefaults(expression).pair
    let type = decoded.type
    let defaults = decoded.defaults
    #expect(diagnostics.isEmpty)
    #expect(defaults != nil)

    let text = HCLTypeExpression.typeString(type)
    #expect(text.hasPrefix("list(list("))
    #expect(text.count == depth * 6 + "object({a=number})".count)

    // A deep exact type has its error at the leaf.
    let (_, exactDiagnostics) = HCLTypeExpression.type(expression).pair
    #expect(exactDiagnostics.count == 1)
  }

  /// Applies deep defaults on a 512 KiB thread. The value is tuples,
  /// because for lists each level unifies the types of the levels below
  /// it, so the time grows with the cube of the depth.
  @Test func deeplyNestedApplyOnSmallStack() async {
    let depth = 100_000
    let expression = parse(Self.deepSource(depth))
    let result = await onSmallStack(expression) { expression in
      let defaults = HCLTypeExpression.typeConstraintAndDefaults(expression).value.defaults
      var value = CtyValue.object(["a": .null(.number)])
      var want = CtyValue.object(["a": .number(1)])
      for _ in 0..<depth {
        value = .tuple([value])
        want = .tuple([want])
      }
      return defaults?.applied(to: value) == want
    }
    #expect(result)
  }

  /// Compares deep defaults on a 512 KiB thread. Each level compares
  /// types as deep as the rest of the tree, so the time is quadratic in
  /// the depth, and this depth is smaller.
  @Test func deeplyNestedEqualityOnSmallStack() async {
    let depth = 2_000
    let expression = parse(Self.deepSource(depth))
    let shallower = parse(Self.deepSource(depth - 1))
    let result = await onSmallStack((expression, shallower)) { expression, shallower in
      let defaults = HCLTypeExpression.typeConstraintAndDefaults(expression).value.defaults
      let again = HCLTypeExpression.typeConstraintAndDefaults(expression).value.defaults
      let other = HCLTypeExpression.typeConstraintAndDefaults(shallower).value.defaults
      return (defaults == again, defaults == other)
    }
    #expect(result == (true, false))
  }
}
