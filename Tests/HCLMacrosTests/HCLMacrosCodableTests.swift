// The conformance that @HCLCodable writes. HCLWriteTests has the tests of
// typed encoding itself, with field lists written by hand. Here, the test
// checks only that the list that the macro writes from each field macro
// both decodes and encodes, including a block list, which the macros write
// as a block field.

import Cty
import HCL
import HCLMacros
import HCLWrite
import Testing

@HCLCodable
private struct Listener: Equatable {
  @HCLLabel let name: String
  @HCLAttribute let port: Int
}

@HCLCodable
private struct Tree: Equatable {
  @HCLAttribute var name: String?
  @HCLBlock("a") var children: HCLBlockList<Tree> = []
}

@HCLCodable
private struct Settings: Equatable {
  @HCLAttribute var replicas = 1
}

@HCLCodable
private struct Service: Equatable {
  @HCLLabel var name = ""
  @HCLAttribute("image_name") var image = ""
  @HCLAttribute var port: Int?
  @HCLBlock("listener") var listeners: [Listener] = []
  @HCLBlock var tree: Tree?
  @HCLRemainingBody var settings = Settings()
  @HCLDefinitionRange var definitionRange = HCLRange.unknown
}

@HCLCodable
private struct Config: Equatable {
  @HCLBlock("service") var services: [Service] = []
}

@Suite struct HCLMacrosCodableTests {
  @Test func roundTrip() throws {
    var service = Service()
    service.name = "web"
    service.image = "nginx"
    service.port = 80
    service.listeners = [Listener(name: "http", port: 8080)]
    service.tree = Tree(name: "x", children: [Tree(name: "y")])
    service.settings = Settings(replicas: 3)
    let config = Config(services: [service])

    let file = HCLWrite.File()
    try HCLEncoder().encode(config, into: file.body)
    let (parsed, parseDiagnostics) = HCLSyntax.parseConfiguration(file.bytes, filename: "test.hcl")
      .pair
    try #require(!parseDiagnostics.hasErrors, "\(parseDiagnostics)")
    let (decoded, diagnostics) = HCLDecoder().decode(Config.self, from: parsed.body)
      .pair
    #expect(diagnostics.isEmpty, "\(diagnostics)")

    // The definition range comes from the new source.
    var expected = config
    expected.services[0].definitionRange = try #require(decoded?.services.first?.definitionRange)
    #expect(decoded == expected)
  }
}
