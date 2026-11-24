import Cty
import HCLExtensions
import Testing

private typealias Defaults = HCLTypeExpression.Defaults

private let simpleObject = CtyType.object(["a": .string, "b": .bool], optional: ["b"])
private let nestedObject = CtyType.object(["c": simpleObject, "d": .number], optional: ["c"])

private let requiredOptional = CtyType.object(
  ["required": .string, "optional": .string], optional: ["optional"])
private let requiredOptionalObject = CtyType.object(
  [
    "required": .string,
    "optional_object": .object(
      ["nested_required": .string, "nested_optional": .string], optional: ["nested_optional"]),
  ], optional: ["optional_object"])
private let unsetDefaults = Defaults(
  type: requiredOptionalObject,
  defaultValues: [
    "optional_object": .object([
      "nested_required": .string("required"), "nested_optional": .null(.string),
    ])
  ],
  children: [
    .attribute("optional_object"): Defaults(
      type: .object(
        ["nested_required": .string, "nested_optional": .string], optional: ["nested_optional"]),
      defaultValues: ["nested_optional": .string("optional")])
  ])

private let taintsObject = CtyType.object(
  ["name": .string, "taints": .list(.map(.dynamic))], optional: ["name", "taints"])
private let taintsDefaults = Defaults(
  type: .list(taintsObject),
  children: [
    .element: Defaults(
      type: taintsObject,
      defaultValues: [
        "name": .string("default"), "taints": .emptyList(of: .map(.dynamic)),
      ])
  ])
private let envoy = try! CtyValue.object([
  "name": .string("node-envoy-32"),
  "taints": .list([
    .map(["key": .string("etsy.com/nodepool"), "value": .string("envoy")])
  ]),
])

private let rulesObject = CtyType.object(
  [
    "description": .string,
    "destination_ports": .list(.string),
    "destination_addresses": .list(.string),
    "translated_address": .string,
    "translated_port": .string,
  ], optional: ["destination_addresses"])
private let firewallObject = CtyType.object(
  ["description": .string, "rules": .map(rulesObject)], optional: ["description"])
private let mysqlRules = try! CtyValue.object([
  "description": .string("Port forward"),
  "destination_ports": .list([.string("3306")]),
  "destination_addresses": .list([.string("192.168.0.1")]),
  "translated_address": .string("192.168.0.1"),
  "translated_port": .string("3306"),
])

private let fooObject = CtyType.object(["foo": .string], optional: ["foo"])

@Suite struct HCLTypeExprDefaultsTests {
  static let testCases: [(String, HCLTypeExpression.Defaults, CtyValue, CtyValue)] = try! [
    // Nothing happens when there are no default values and no children.
    (
      "no defaults",
      Defaults(type: .map(.string)),
      .map(["a": .string("foo"), "b": .string("bar")]),
      .map(["a": .string("foo"), "b": .string("bar")])
    ),
    // Passing a map which does not include one of the attributes with a
    // default results in the default being applied to the output. Output
    // is always an object.
    (
      "simple object with defaults applied",
      Defaults(type: simpleObject, defaultValues: ["b": .true]),
      .map(["a": .string("foo")]),
      .map(["a": .string("foo"), "b": .string("true")])
    ),
    // Unknown values may be assigned to root modules during validation,
    // and we cannot apply defaults at that time.
    (
      "simple object with defaults but unknown value",
      Defaults(type: simpleObject, defaultValues: ["b": .true]),
      .unknown(.map(.string)),
      .unknown(.map(.string))
    ),
    // Defaults do not override attributes which are present in the given
    // value.
    (
      "simple object with optional attributes specified",
      Defaults(type: simpleObject, defaultValues: ["b": .true]),
      .map(["a": .string("foo"), "b": .string("false")]),
      .map(["a": .string("foo"), "b": .string("false")])
    ),
    // Defaults will replace explicit nulls.
    (
      "object with explicit null for attribute with default",
      Defaults(type: simpleObject, defaultValues: ["b": .true]),
      .map(["a": .string("foo"), "b": .null(.string)]),
      .map(["a": .string("foo"), "b": .string("true")])
    ),
    // Defaults can be specified at any level of depth and will be applied
    // so long as there is a parent value to populate.
    (
      "nested object with defaults applied",
      Defaults(
        type: nestedObject,
        children: [.attribute("c"): Defaults(type: simpleObject, defaultValues: ["b": .false])]),
      .object(["c": .object(["a": .string("foo")]), "d": .number(5)]),
      .object(["c": .object(["a": .string("foo"), "b": .false]), "d": .number(5)])
    ),
    // Testing traversal of collections.
    (
      "map of objects with defaults applied",
      Defaults(
        type: .map(simpleObject),
        children: [.element: Defaults(type: simpleObject, defaultValues: ["b": .true])]),
      .map(["f": .object(["a": .string("foo")]), "b": .object(["a": .string("bar")])]),
      .map([
        "f": .object(["a": .string("foo"), "b": .true]),
        "b": .object(["a": .string("bar"), "b": .true]),
      ])
    ),
    // A map variable value specified in a tfvars file will be an object,
    // in which case we must still traverse the defaults structure
    // correctly.
    (
      "map of objects with defaults applied, given object instead of map",
      Defaults(
        type: .map(simpleObject),
        children: [.element: Defaults(type: simpleObject, defaultValues: ["b": .true])]),
      .object(["f": .object(["a": .string("foo")]), "b": .object(["a": .string("bar")])]),
      .object([
        "f": .object(["a": .string("foo"), "b": .true]),
        "b": .object(["a": .string("bar"), "b": .true]),
      ])
    ),
    // Another example of a collection type, this time exercising the code
    // processing a tuple input.
    (
      "list of objects with defaults applied",
      Defaults(
        type: .list(simpleObject),
        children: [.element: Defaults(type: simpleObject, defaultValues: ["b": .true])]),
      .tuple([.object(["a": .string("foo")]), .object(["a": .string("bar")])]),
      .tuple([
        .object(["a": .string("foo"), "b": .true]),
        .object(["a": .string("bar"), "b": .true]),
      ])
    ),
    // Unlike collections, tuple variable types can have defaults for
    // multiple element types.
    (
      "tuple of objects with defaults applied",
      Defaults(
        type: .tuple([simpleObject, nestedObject]),
        children: [
          .index(0): Defaults(type: simpleObject, defaultValues: ["b": .false]),
          .index(1): Defaults(
            type: nestedObject,
            defaultValues: ["c": .object(["a": .string("default"), "b": .true])]),
        ]),
      .tuple([.object(["a": .string("foo")]), .object(["d": .number(5)])]),
      .tuple([
        .object(["a": .string("foo"), "b": .false]),
        .object(["c": .object(["a": .string("default"), "b": .true]), "d": .number(5)]),
      ])
    ),
    // More complex cases with deeply nested defaults, testing the "default
    // within a default" edges.
    (
      "set of nested objects, no default sub-object",
      Defaults(
        type: .set(nestedObject),
        children: [
          .element: Defaults(
            type: nestedObject,
            children: [.attribute("c"): Defaults(type: simpleObject, defaultValues: ["b": .true])])
        ]),
      .tuple([
        .object(["c": .object(["a": .string("foo")]), "d": .number(5)]),
        .object(["d": .number(7)]),
      ]),
      .tuple([
        .object(["c": .object(["a": .string("foo"), "b": .true]), "d": .number(5)]),
        // No default value for "c" specified, so none applied. The convert
        // stage will fill in a null.
        .object(["d": .number(7)]),
      ])
    ),
    (
      "set of nested objects, empty default sub-object",
      Defaults(
        type: .set(nestedObject),
        children: [
          .element: Defaults(
            type: nestedObject,
            // This is a convenient shorthand which causes a missing
            // sub-object to be filled with an object with all of the
            // default values specified in the sub-object's type.
            defaultValues: ["c": .emptyObject],
            children: [.attribute("c"): Defaults(type: simpleObject, defaultValues: ["b": .true])])
        ]),
      .tuple([
        .object(["c": .object(["a": .string("foo")]), "d": .number(5)]),
        .object(["d": .number(7)]),
      ]),
      .tuple([
        .object(["c": .object(["a": .string("foo"), "b": .true]), "d": .number(5)]),
        // Default value for "b" is applied to the empty object specified
        // as the default for "c"
        .object(["c": .object(["b": .true]), "d": .number(7)]),
      ])
    ),
    (
      "set of nested objects, overriding default sub-object",
      Defaults(
        type: .set(nestedObject),
        children: [
          .element: Defaults(
            type: nestedObject,
            // If no value is given for "c", we use this object of
            // non-default values instead. These take precedence over the
            // default values specified in the child type.
            defaultValues: ["c": .object(["a": .string("fallback"), "b": .false])],
            children: [.attribute("c"): Defaults(type: simpleObject, defaultValues: ["b": .true])])
        ]),
      .tuple([
        .object(["c": .object(["a": .string("foo")]), "d": .number(5)]),
        .object(["d": .number(7)]),
      ]),
      .tuple([
        .object(["c": .object(["a": .string("foo"), "b": .true]), "d": .number(5)]),
        // The default value for "b" is not applied, as the default value
        // for "c" includes a non-default value already.
        .object(["c": .object(["a": .string("fallback"), "b": .false]), "d": .number(7)]),
      ])
    ),
    (
      "set of nested objects, nulls in default sub-object overridden",
      Defaults(
        type: .set(nestedObject),
        children: [
          .element: Defaults(
            type: nestedObject,
            // The default value for "c" is used to prepopulate the nested
            // object's value if not specified, but the null default for
            // its "b" attribute will be overridden by the default
            // specified in the child type.
            defaultValues: ["c": .object(["a": .string("fallback"), "b": .null(.bool)])],
            children: [.attribute("c"): Defaults(type: simpleObject, defaultValues: ["b": .true])])
        ]),
      .tuple([
        .object(["c": .object(["a": .string("foo")]), "d": .number(5)]),
        .object(["d": .number(7)]),
      ]),
      .tuple([
        .object(["c": .object(["a": .string("foo"), "b": .true]), "d": .number(5)]),
        // The default value for "b" overrides the explicit null in the
        // default value for "c".
        .object(["c": .object(["a": .string("fallback"), "b": .true]), "d": .number(7)]),
      ])
    ),
    (
      "null objects do not get default values inserted",
      Defaults(type: requiredOptional, defaultValues: ["optional": .string("optional")]),
      .null(.object(["required": .string, "optional": .string])),
      .null(.object(["required": .string, "optional": .string]))
    ),
    (
      "defaults with unset defaults are still applied (null)",
      unsetDefaults,
      .object([
        "required": .string("required"),
        // optional_object is explicitly set to null for this test case.
        "optional_object": .null(
          .object(["nested_required": .string, "nested_optional": .string])),
      ]),
      .object([
        "required": .string("required"),
        "optional_object": .object([
          "nested_required": .string("required"), "nested_optional": .string("optional"),
        ]),
      ])
    ),
    (
      "defaults with unset defaults are still applied (missing)",
      unsetDefaults,
      .object([
        "required": .string("required")
        // optional_object is missing but not null for this test case.
      ]),
      .object([
        "required": .string("required"),
        "optional_object": .object([
          "nested_required": .string("required"), "nested_optional": .string("optional"),
        ]),
      ])
    ),
    // https://discuss.hashicorp.com/t/request-for-feedback-optional-object-type-attributes-with-defaults-in-v1-3-alpha/40550/6?u=alisdair
    (
      "all child and nested values are optional with defaults",
      Defaults(
        type: .object(
          [
            "settings": .object(
              ["setting_one": .string, "setting_two": .number],
              optional: ["setting_one", "setting_two"])
          ], optional: ["settings"]),
        defaultValues: ["settings": .emptyObject],
        children: [
          .attribute("settings"): Defaults(
            type: .object(
              ["setting_one": .string, "setting_two": .string],
              optional: ["setting_one", "setting_two"]),
            defaultValues: ["setting_one": .string(""), "setting_two": .number(0)])
        ]),
      .emptyObject,
      .object(["settings": .object(["setting_one": .string(""), "setting_two": .number(0)])])
    ),
    (
      "all nested values are optional with defaults, but direct child has no default",
      Defaults(
        type: .object(
          [
            "settings": .object(
              ["setting_one": .string, "setting_two": .number],
              optional: ["setting_one", "setting_two"])
          ], optional: ["settings"]),
        children: [
          .attribute("settings"): Defaults(
            type: .object(
              ["setting_one": .string, "setting_two": .string],
              optional: ["setting_one", "setting_two"]),
            defaultValues: ["setting_one": .string(""), "setting_two": .number(0)])
        ]),
      .emptyObject,
      .emptyObject
    ),
    (
      "tuples retain custom values and dynamic types",
      taintsDefaults,
      .tuple([.object(["name": .string("node-pool-32")]), envoy]),
      .tuple([
        .object([
          "name": .string("node-pool-32"), "taints": .emptyList(of: .map(.dynamic)),
        ]),
        envoy,
      ])
    ),
    (
      "lists merge dynamic types with concrete types",
      taintsDefaults,
      .list([
        .object(["name": .string("node-pool-32"), "taints": .null(.list(.map(.string)))]),
        envoy,
      ]),
      .list([
        .object(["name": .string("node-pool-32"), "taints": .emptyList(of: .map(.string))]),
        envoy,
      ])
    ),
    (
      "applies default safely where possible when types mismatch",
      Defaults(
        type: .map(firewallObject),
        children: [
          .element: Defaults(
            type: firewallObject,
            defaultValues: ["description": .string("unknown")],
            children: [
              .attribute("rules"): Defaults(
                type: .map(rulesObject),
                children: [
                  .element: Defaults(
                    type: rulesObject,
                    defaultValues: ["destination_addresses": .emptyList(of: .string)])
                ])
            ])
        ]),
      .map(["mysql": .object(["rules": mysqlRules])]),
      .map(["mysql": .object(["description": .string("unknown"), "rules": mysqlRules])])
    ),
    (
      "optional attribute with a default can never be null",
      // Important: default is non-null
      Defaults(type: fooObject, defaultValues: ["foo": .string("bar")]),
      // could potentially be null once known
      .object(["foo": .unknown(.string)]),
      // Because the default isn't null we can guarantee that the result
      // cannot be null even if the given value turns out to be.
      .object(["foo": CtyValue.unknown(.string).refinedAsNotNull()])
    ),
    (
      "optional attribute with a null default could be null",
      // Important: default is null
      Defaults(type: fooObject, defaultValues: ["foo": .null(.string)]),
      // could potentially be null once known
      .object(["foo": .unknown(.string)]),
      // The default value is itself null, so this result is nullable.
      .object(["foo": .unknown(.string)])
    ),
    (
      "optional attribute with no default could be null",
      Defaults(type: fooObject),
      // could potentially be null once known
      .object(["foo": .unknown(.string)]),
      // The default value is itself null, so this result is nullable.
      .object(["foo": .unknown(.string)])
    ),
    (
      "optional attribute with non-null unknown value cannot be null",
      // Important: default is null
      Defaults(type: fooObject, defaultValues: ["foo": .null(.string)]),
      .object(["foo": CtyValue.unknown(.string).refinedAsNotNull()]),
      // If the input is guaranteed not null then the default value can't
      // possibly be selected, and so the result can also not be null.
      .object(["foo": CtyValue.unknown(.string).refinedAsNotNull()])
    ),
    (
      "optional attribute with dynamic value can be null",
      // Important: default is non-null
      Defaults(type: fooObject, defaultValues: ["foo": .string("bar")]),
      .object(["foo": .dynamic]),
      // The default value is itself non-null, but dynamic value cannot be
      // refined.
      .object(["foo": .dynamic])
    ),
  ]

  @Test("TestDefaults_Apply", arguments: testCases)
  func apply(name: String, defaults: HCLTypeExpression.Defaults, value: CtyValue, want: CtyValue) {
    let got = defaults.applied(to: value)
    #expect(got == want, "wrong result\ngot:  \(got.debugDescription)")
  }

  /// A default with its own defaults is not refined, as in Go, so a marked
  /// default works. go-hcl gives this result.
  @Test func markedDefaultWithChildDefaults() throws {
    let inner = CtyType.object(["x": .string], optional: ["x"])
    let defaults = Defaults(
      type: .object(["a": inner], optional: ["a"]),
      defaultValues: ["a": CtyValue.object(["x": .null(.string)]).marked("s")],
      children: [.attribute("a"): Defaults(type: inner, defaultValues: ["x": .string("y")])])
    let got = defaults.applied(to: .object(["a": .null(inner)]))
    #expect(got == .object(["a": CtyValue.object(["x": .string("y")]).marked("s")]))
  }
}
