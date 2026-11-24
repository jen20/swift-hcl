import Cty
import HCL
import HCLExtensions
import Testing

/// Gets the type with ``HCLTypeExpression/type(_:)`` (exact types) or
/// ``HCLTypeExpression/typeConstraint(_:)`` (constraints, with no defaults).
private func getType(
  _ expression: any HCLExpression, constraint: Bool
) -> HCLResult<CtyType> {
  constraint ? HCLTypeExpression.typeConstraint(expression) : HCLTypeExpression.type(expression)
}

/// Checks the diagnostics: no diagnostics if no error is
/// wanted, or else an error with the wanted detail.
private func checkDiagnostics(_ diagnostics: HCLDiagnostics, wantError: String) {
  if wantError.isEmpty {
    for diagnostic in diagnostics {
      Issue.record("\(diagnostic)")
    }
  } else {
    let found = diagnostics.contains { $0.severity == .error && $0.detail == wantError }
    #expect(found, "missing expected error detail message: \(wantError)\n\(diagnostics)")
  }
}

private func parse(_ source: String) -> any HCLExpression {
  let (expression, diagnostics) = HCLSyntax.parseExpression(
    Array(source.utf8), filename: "", start: HCLPosition(line: 1, column: 1, byte: 0)
  ).pair
  #expect(!diagnostics.hasErrors, "failed to parse: \(diagnostics)")
  return expression
}

private struct TestContent: HCLDecodable {
  let expr: (any HCLExpression)?
  static var hclFields: [HCLField<Self>] { [.attribute("expr", \.expr)] }

  init(from fields: HCLDecodedFields<Self>) {
    expr = fields[\.expr]
  }
}

@Suite struct HCLTypeExprGetTypeTests {
  static let getTypeTests: [(String, Bool, CtyType, String)] = [
    // keywords
    ("bool", false, .bool, ""),
    ("number", false, .number, ""),
    ("string", false, .string, ""),
    (
      "any", false, .dynamic,
      #"The keyword "any" cannot be used in this type specification: an exact type is required."#
    ),
    ("any", true, .dynamic, ""),
    (
      "list", false, .dynamic,
      "The list type constructor requires one argument specifying the element type."
    ),
    (
      "map", false, .dynamic,
      "The map type constructor requires one argument specifying the element type."
    ),
    (
      "set", false, .dynamic,
      "The set type constructor requires one argument specifying the element type."
    ),
    (
      "object", false, .dynamic,
      "The object type constructor requires one argument specifying the attribute types and values as a map."
    ),
    (
      "tuple", false, .dynamic,
      "The tuple type constructor requires one argument specifying the element types as a list."
    ),

    // constructors
    (
      "bool()", false, .dynamic,
      #"Primitive type keyword "bool" does not expect arguments."#
    ),
    (
      "number()", false, .dynamic,
      #"Primitive type keyword "number" does not expect arguments."#
    ),
    (
      "string()", false, .dynamic,
      #"Primitive type keyword "string" does not expect arguments."#
    ),
    (
      "any()", false, .dynamic,
      #"Type constraint keyword "any" does not expect arguments."#
    ),
    (
      "any()", true, .dynamic,
      #"Type constraint keyword "any" does not expect arguments."#
    ),
    ("list(string)", false, .list(.string), ""),
    ("set(string)", false, .set(.string), ""),
    ("map(string)", false, .map(.string), ""),
    (
      "list()", false, .dynamic,
      "The list type constructor requires one argument specifying the element type."
    ),
    (
      "list(string, string)", false, .dynamic,
      "The list type constructor requires one argument specifying the element type."
    ),
    (
      "list(any)", false, .list(.dynamic),
      #"The keyword "any" cannot be used in this type specification: an exact type is required."#
    ),
    ("list(any)", true, .list(.dynamic), ""),
    ("object({})", false, .emptyObject, ""),
    ("object({name=string})", false, .object(["name": .string]), ""),
    (
      #"object({"name"=string})"#, false, .emptyObject,
      "Object constructor map keys must be attribute names."
    ),
    (
      "object({name=nope})", false, .object(["name": .dynamic]),
      #"The keyword "nope" is not a valid type specification."#
    ),
    (
      "object()", false, .dynamic,
      "The object type constructor requires one argument specifying the attribute types and values as a map."
    ),
    (
      "object(string)", false, .dynamic,
      "Object type constructor requires a map whose keys are attribute names and whose values are the corresponding attribute types."
    ),
    ("tuple([])", false, .emptyTuple, ""),
    ("tuple([string, bool])", false, .tuple([.string, .bool]), ""),
    (
      "tuple([nope])", false, .tuple([.dynamic]),
      #"The keyword "nope" is not a valid type specification."#
    ),
    (
      "tuple()", false, .dynamic,
      "The tuple type constructor requires one argument specifying the element types as a list."
    ),
    (
      "tuple(string)", false, .dynamic,
      "Tuple type constructor requires a list of element types."
    ),
    (
      "shwoop(string)", false, .dynamic,
      #"Keyword "shwoop" is not a valid type constructor."#
    ),
    (
      #"list("string")"#, false, .list(.dynamic),
      "A type specification is either a primitive type keyword (bool, number, string) or a complex type constructor call, like list(string)."
    ),

    // More interesting combinations
    ("list(object({}))", false, .list(.emptyObject), ""),
    ("list(map(tuple([])))", false, .list(.map(.emptyTuple)), ""),

    // Optional modifier
    (
      "object({name=string,age=optional(number)})", true,
      .object(["name": .string, "age": .number], optional: ["age"]), ""
    ),
    (
      "object({name=string,meta=optional(any)})", true,
      .object(["name": .string, "meta": .dynamic], optional: ["meta"]), ""
    ),
    (
      "object({name=string,age=optional(number)})", false,
      .object(["name": .string, "age": .number]),
      "Optional attribute modifier is only for type constraints, not for exact types."
    ),
    (
      "object({name=string,meta=optional(any)})", false,
      .object(["name": .string, "meta": .dynamic]),
      "Optional attribute modifier is only for type constraints, not for exact types."
    ),
    (
      "object({name=string,meta=optional()})", true, .object(["name": .string]),
      "Optional attribute modifier requires the attribute type as its argument."
    ),
    (
      #"object({name=string,meta=optional(string, "hello")})"#, true,
      .object(["name": .string, "meta": .string]),
      "Optional attribute modifier expects only one argument: the attribute type."
    ),
    (
      "optional(string)", false, .dynamic,
      #"Keyword "optional" is valid only as a modifier for object type attributes."#
    ),
    (
      "optional", false, .dynamic,
      #"The keyword "optional" is not a valid type specification."#
    ),
  ]

  @Test("TestGetType", arguments: getTypeTests)
  func getTypeNative(source: String, constraint: Bool, want: CtyType, wantError: String) {
    let (got, diagnostics) = getType(parse(source), constraint: constraint).pair
    checkDiagnostics(diagnostics, wantError: wantError)
    #expect(
      got == want, "wrong result\ngot:  \(got.debugDescription)\nwant: \(want.debugDescription)")
  }

  // These cases check the JSON syntax, which calls the native syntax parser
  // that TestGetType covers.
  static let getTypeJSONTests: [(String, Bool, CtyType, String)] = [
    (#"{"expr":"bool"}"#, false, .bool, ""),
    (#"{"expr":"list(bool)"}"#, false, .list(.bool), ""),
    (
      #"{"expr":"list"}"#, false, .dynamic,
      "The list type constructor requires one argument specifying the element type."
    ),
  ]

  @Test("TestGetTypeJSON", arguments: getTypeJSONTests)
  func getTypeJSON(source: String, constraint: Bool, want: CtyType, wantError: String) throws {
    let (file, parseDiagnostics) = HCLJSON.parseConfiguration(Array(source.utf8), filename: "").pair
    #expect(!parseDiagnostics.hasErrors, "failed to parse: \(parseDiagnostics)")

    let (content, decodeDiagnostics) = HCLDecoder().decode(TestContent.self, from: file.body).pair
    #expect(!decodeDiagnostics.hasErrors, "failed to decode: \(decodeDiagnostics)")
    let expression = try #require(content?.expr)

    let (got, diagnostics) = getType(expression, constraint: constraint).pair
    checkDiagnostics(diagnostics, wantError: wantError)
    #expect(
      got == want, "wrong result\ngot:  \(got.debugDescription)\nwant: \(want.debugDescription)")
  }

  static let getTypeDefaultsTests: [(String, HCLTypeExpression.Defaults?, String)] = try! {
    typealias Defaults = HCLTypeExpression.Defaults
    let objectAB = CtyType.object(["a": .string, "b": .number], optional: ["b"])
    let objectABDefaults = Defaults(type: objectAB, defaultValues: ["b": .number(5)])
    let requiredOptional = CtyType.object(
      ["required": .string, "optional": .string], optional: ["optional"])
    let operationsType = CtyType.object(
      ["operations": .list(.string), "type": .string], optional: ["operations", "type"])
    return try [
      // primitive types have nil defaults
      ("bool", nil, ""),
      ("number", nil, ""),
      ("string", nil, ""),
      ("any", nil, ""),

      // complex structures with no defaults have nil defaults
      ("map(string)", nil, ""),
      ("set(number)", nil, ""),
      ("tuple([number, string])", nil, ""),
      ("object({ a = string, b = number })", nil, ""),
      ("map(list(object({ a = string, b = optional(number) })))", nil, ""),

      // object optional attribute with defaults
      ("object({ a = string, b = optional(number, 5) })", objectABDefaults, ""),

      // nested defaults
      (
        "object({ a = optional(object({ b = optional(number, 5) }), {}) })",
        Defaults(
          type: .object(
            ["a": .object(["b": .number], optional: ["b"])], optional: ["a"]),
          defaultValues: ["a": .object(["b": .null(.number)])],
          children: [
            .attribute("a"): Defaults(
              type: .object(["b": .number], optional: ["b"]),
              defaultValues: ["b": .number(5)])
          ]),
        ""
      ),

      // collections of objects with defaults
      (
        "map(object({ a = string, b = optional(number, 5) }))",
        Defaults(type: .map(objectAB), children: [.element: objectABDefaults]), ""
      ),
      (
        "list(object({ a = string, b = optional(number, 5) }))",
        Defaults(type: .list(objectAB), children: [.element: objectABDefaults]), ""
      ),
      (
        "set(object({ a = string, b = optional(number, 5) }))",
        Defaults(type: .set(objectAB), children: [.element: objectABDefaults]), ""
      ),

      // tuples containing objects with defaults work differently from
      // collections
      (
        "tuple([string, bool, object({ a = string, b = optional(number, 5) })])",
        Defaults(
          type: .tuple([.string, .bool, objectAB]), children: [.index(2): objectABDefaults]), ""
      ),

      // Lists should remove optional metadata from the concrete default
      // values.
      (
        "object({ list = optional(list(object({ required = string, optional = optional(string) })), [])})",
        Defaults(
          type: .object(["list": .list(requiredOptional)], optional: ["list"]),
          defaultValues: [
            "list": .emptyList(of: .object(["required": .string, "optional": .string]))
          ]),
        ""
      ),

      // Lists should remove optional metadata from the concrete default
      // values but should still apply recursive defaults.
      (
        #"object({ list = optional(list(object({ required = string, optional = optional(string, "optional") })), [{ required = "required" }])})"#,
        Defaults(
          type: .object(["list": .list(requiredOptional)], optional: ["list"]),
          defaultValues: [
            "list": .list([.object(["required": .string("required"), "optional": .null(.string)])])
          ],
          children: [
            .attribute("list"): Defaults(
              type: .list(requiredOptional),
              children: [
                .element: Defaults(
                  type: requiredOptional, defaultValues: ["optional": .string("optional")])
              ])
          ]),
        ""
      ),

      // incompatible default value causes an error
      (
        #"object({ a = optional(string, "hello"), b = optional(number, true) })"#,
        Defaults(
          type: .object(["a": .string, "b": .number], optional: ["a", "b"]),
          defaultValues: ["a": .string("hello")]),
        "This default value is not compatible with the attribute's type constraint: number required, but have bool."
      ),

      // Too many arguments
      (
        #"object({name=string,meta=optional(string, "hello", "world")})"#, nil,
        "Optional attribute modifier expects at most two arguments: the attribute type, and a default value."
      ),

      // Duplicate arguments.
      (
        #"map(object({operations=optional(list(string), []),type=optional(string, "ABC"),type=optional(number)}))"#,
        Defaults(
          type: .map(operationsType),
          children: [
            .element: Defaults(
              type: operationsType,
              defaultValues: [
                "operations": .emptyList(of: .string), "type": .string("ABC"),
              ])
          ]),
        "Object constructor map keys must be unique."
      ),
    ]
  }()

  @Test("TestGetTypeDefaults", arguments: getTypeDefaultsTests)
  func getTypeDefaults(source: String, want: HCLTypeExpression.Defaults?, wantError: String) {
    let (decoded, diagnostics) = HCLTypeExpression.typeConstraintAndDefaults(parse(source)).pair
    let got = decoded.defaults
    checkDiagnostics(diagnostics, wantError: wantError)
    #expect(got == want, "wrong result")
  }
}
