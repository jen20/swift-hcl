// The forms of a type that @HCLDecodable accepts beyond the cases of
// HCLMacrosDecodeTests.

import Cty
import HCL
import HCLMacros
import Testing

/// A public type gets public members.
@HCLDecodable
public struct PublicService {
  @HCLLabel let name: String
  @HCLAttribute let port: Int?
}

/// The type has another initializer, which it keeps.
@HCLDecodable
private struct WithOtherInit: Equatable {
  @HCLAttribute let `default`: String
  @HCLMacros.HCLAttribute("other", default: 0) let count: Int
  var notDecoded = 7

  init(default: String) {
    self.default = `default`
    count = 0
  }
}

/// A `var` keeps its value as the default of an optional attribute.
@HCLDecodable
private struct VarDefaults {
  @HCLAttribute var replicas = 1
  @HCLAttribute("label") var name: String? = "none"
}

/// The type writes its own init(from:), so the macro writes only
/// hclFields.
@HCLDecodable
private struct OwnInit {
  @HCLAttribute let name: String

  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name].uppercased()
  }
}

/// The type already conforms, so the extension adds no conformance.
@HCLDecodable
private struct AlreadyConforms: HCLDecodable {
  @HCLAttribute let name: String
}

struct OuterForMacros {
  @HCLDecodable
  struct Nested {
    @HCLAttribute let name: String
  }
}

@HCLDecodable
private struct Generic<V: Decodable & Sendable> {
  @HCLAttribute let value: V?
}

private func decode<T: HCLDecodable>(_ source: String, as type: T.Type) -> HCLResult<T?> {
  let (file, parseDiagnostics) = HCLSyntax.parseConfiguration(
    Array(source.utf8), filename: "test.hcl"
  ).pair
  #expect(parseDiagnostics.isEmpty, "\(parseDiagnostics)")
  return HCLDecoder().decode(T.self, from: file.body)
}

@Suite struct HCLMacrosExtraTests {
  @Test func publicTypeDecodesFromBlock() {
    let (file, _) = HCLSyntax.parseConfiguration(
      Array("service \"web\" {\n  port = 80\n}\n".utf8), filename: "test.hcl"
    ).pair
    let content = file.body.content(
      matching: HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "service", labelNames: ["name"])])
    ).value
    let (value, diagnostics) = HCLDecoder().decode(PublicService.self, from: content.blocks[0].body)
      .pair
    #expect(diagnostics.isEmpty, "\(diagnostics)")
    #expect(PublicService.hclBodySchema.attributes.map(\.name) == ["port"])
    #expect(value?.port == 80)
  }

  @Test func otherInitAndBacktickedName() {
    let (value, diagnostics) = decode("default = \"x\"\nother = 3\n", as: WithOtherInit.self).pair
    #expect(diagnostics.isEmpty, "\(diagnostics)")
    #expect(value?.default == "x")
    #expect(value?.count == 3)
    #expect(value?.notDecoded == 7)
    #expect(
      WithOtherInit.hclBodySchema.attributes == [
        HCLAttributeSchema(name: "default", isRequired: true), HCLAttributeSchema(name: "other"),
      ])
    #expect(WithOtherInit(default: "y").count == 0)

    let (missing, _) = decode("default = \"x\"\n", as: WithOtherInit.self).pair
    #expect(missing?.count == 0)
  }

  @Test func varDefaults() {
    let (value, diagnostics) = decode("\n", as: VarDefaults.self).pair
    #expect(diagnostics.isEmpty, "\(diagnostics)")
    #expect(value?.replicas == 1)
    #expect(value?.name == "none")

    let (set, _) = decode("replicas = 3\nlabel = \"x\"\n", as: VarDefaults.self).pair
    #expect(set?.replicas == 3)
    #expect(set?.name == "x")
  }

  @Test func ownInit() {
    let (value, diagnostics) = decode("name = \"x\"\n", as: OwnInit.self).pair
    #expect(diagnostics.isEmpty, "\(diagnostics)")
    #expect(value?.name == "X")
  }

  @Test func alreadyConforms() {
    let (value, diagnostics) = decode("name = \"x\"\n", as: AlreadyConforms.self).pair
    #expect(diagnostics.isEmpty, "\(diagnostics)")
    #expect(value?.name == "x")
  }

  @Test func nestedType() {
    let (value, diagnostics) = decode("name = \"x\"\n", as: OuterForMacros.Nested.self).pair
    #expect(diagnostics.isEmpty, "\(diagnostics)")
    #expect(value?.name == "x")
  }

  @Test func genericType() {
    let (value, diagnostics) = decode("value = 5\n", as: Generic<Int>.self).pair
    #expect(diagnostics.isEmpty, "\(diagnostics)")
    #expect(value?.value == 5)
  }
}
