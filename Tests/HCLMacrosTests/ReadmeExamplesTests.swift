import Cty
import CtyMessagePack
import CtyStdlib
import Foundation
import HCL
import HCLMacros
import HCLWrite
import Testing

// The examples of the README, as code that compiles and runs. The last
// test makes sure that each line of Swift in the README is also here. An
// example reads "app.hcl", and the tests read a temporary file, so `path`
// stands for that name.

@HCLDecodable
private struct Config {
  @HCLAttribute let name: String
  @HCLBlock("service") let services: [Service]
}

@HCLDecodable
private struct Service {
  @HCLLabel let name: String
  @HCLAttribute let image: String
  @HCLAttribute(default: 1) let replicas: Int
  @HCLAttribute let port: Int?
}

private struct Listener: HCLDecodable {
  let protocolName: String
  let port: Int

  static var hclFields: [HCLField<Self>] {
    [
      .attribute("protocol", \.protocolName),
      .attribute("port", \.port),
    ]
  }

  init(from fields: HCLDecodedFields<Self>) {
    protocolName = fields[\.protocolName]
    port = fields[\.port]
  }
}

@HCLDecodable
private struct Module {
  @HCLLabel let name: String
  @HCLBlock("module") let modules: HCLBlockList<Module>
}

private let context = HCLEvaluationContext(
  variables: [
    "env": "production",
    "version": "1.27",
  ],
  functions: [
    "upper": .upper
  ]
)

/// The text of the code blocks of the README in a language.
private func codeBlocks(_ language: String) throws -> [String] {
  let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../..")
  let readme = try String(contentsOf: root.appending(path: "README.md"), encoding: .utf8)
  return readme.components(separatedBy: "\n```\(language)\n").dropFirst().map {
    $0.components(separatedBy: "\n```")[0] + "\n"
  }
}

/// Calls the closure with the path of a file that has the content.
private func withFile<R>(_ content: String, _ body: (String) throws -> R) throws -> R {
  let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: directory) }
  let file = directory.appending(path: "app.hcl")
  try Data(content.utf8).write(to: file)
  return try body(file.path(percentEncoded: false))
}

@Suite struct ReadmeExamplesTests {
  @Test func decodesTheConfiguration() throws {
    try withFile(codeBlocks("hcl")[0]) { path in
      let config = try HCLDecoder(context: context).decode(Config.self, contentsOf: path)

      #expect(config.name == "PRODUCTION")
      #expect(config.services.map(\.name) == ["web", "worker"])
      #expect(config.services.map(\.image) == ["nginx:1.27", "worker:1.27"])
      #expect(config.services[0].replicas == 3)
      #expect(config.services[1].replicas == 1)
      #expect(config.services[1].port == nil)
    }
  }

  @Test func showsTheDiagnostics() throws {
    let source = try codeBlocks("hcl")[0]
      .replacing("${version}\"\n  replicas", with: "${versoin}\"\n  replicas")
    let wanted = try #require(codeBlocks("text").first)

    // The example uses `error.files`, so the error must have its type.
    func decodingText(_ path: String) -> String {
      do {
        let config = try HCLDecoder(context: context).decode(Config.self, contentsOf: path)
        return "\(config)"
      } catch {
        let writer = HCLDiagnosticTextWriter(files: error.files, width: 78)
        return writer.text(for: error.diagnostics)
      }
    }
    try withFile(source) { path in
      #expect(decodingText(path).replacing(path, with: "app.hcl") == wanted + "\n")
    }

    try withFile(source) { path in
      let source = try String(contentsOfFile: path, encoding: .utf8)
      let parsed = HCLSyntax.parseConfiguration(source, filename: "app.hcl")
      let decoded = HCLDecoder(context: context).decode(Config.self, from: parsed.value.body)
      let diagnostics = parsed.diagnostics + decoded.diagnostics

      #expect(diagnostics.hasErrors)
      if diagnostics.hasErrors {
        let writer = HCLDiagnosticTextWriter(files: ["app.hcl": parsed.value], width: 78)
        #expect(writer.text(for: diagnostics) == wanted + "\n")
      }
    }
  }

  @Test func decodesWithoutMacros() throws {
    let source = "protocol = \"tcp\"\nport = 80\n"
    let listener = try withFile(source) { path in
      try HCLDecoder().decode(Listener.self, contentsOf: path)
    }
    #expect(listener.protocolName == "tcp")
    #expect(listener.port == 80)
  }

  @Test func evaluatesAnExpression() throws {
    let expression = try HCLSyntax.parseExpression(
      #"upper(env) == "PRODUCTION""#, filename: "<expr>"
    ).get()
    let value = try expression.evaluate(in: context).get()

    #expect("\(value)" == "true")
  }

  @Test func writesAFile() throws {
    let file = HCLWrite.File()
    try file.body.setAttribute("name", value: "app")
    let web = file.body.appendBlock(type: "service", labels: ["web"])
    try web.body.setAttribute("image", value: "nginx:1.27")
    try web.body.setAttribute("replicas", value: 3)

    #expect(try "\(file)" == codeBlocks("hcl")[1])
  }

  @Test func limitsTheDepthOfBlocks() throws {
    let file = try HCLSyntax.parseConfiguration(codeBlocks("hcl")[0], filename: "app.hcl").get()
    let result = HCLDecoder(context: context, maximumBlockDepth: 100).decode(
      Config.self, from: file.body)
    #expect(result.value?.services.count == 2)

    let nested = try HCLSyntax.parseConfiguration(
      "name = \"\"\nmodule \"b\" {\n}\n", filename: "app.hcl"
    ).get()
    let schema = HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "module", labelNames: ["name"])])
    let content = nested.body.partialContent(matching: schema).value.content
    #expect(content.blocks.first?.labels == ["b"])
    #expect(Module.hclFields.count == 2)
  }

  // The landing pages of the documentation have these examples.
  @Test func documentationExamples() throws {
    let service: CtyValue = ["name": "web", "port": 8080]
    #expect("\(service.type)" == "object({name = string, port = number})")

    let value: CtyValue = ["name": "web"]
    let bytes = try value.messagePackEncoded()
    let copy = try CtyValue(messagePack: bytes, as: value.type)
    #expect(copy == value)

    let name = try CtyFunction.upper("web")
    #expect(name == "WEB")

    let source = "replicas = 1 # more\n"
    let file = try HCLWrite.parseConfiguration(source, filename: "service.hcl").requireValue()
    try file.body.setAttribute("replicas", value: 3)
    #expect("\(file)" == "replicas = 3 # more\n")
  }

  @Test func theReadmeHasTheSameCode() throws {
    /// The text without comments and whitespace.
    func compact(_ text: some StringProtocol) -> String {
      String(
        String(text).replacing(/\/\/.*/, with: "").filter { !$0.isWhitespace }
          .replacing("contentsOf:\"app.hcl\"", with: "contentsOf:path")
          .replacing("contentsOfFile:\"app.hcl\"", with: "contentsOfFile:path"))
    }
    let here = compact(try String(contentsOfFile: #filePath, encoding: .utf8))
    // The first block is for Package.swift. A line that prints is a
    // comparison here.
    for block in try codeBlocks("swift").dropFirst() {
      for line in block.split(separator: "\n") where !line.contains(/^ *print\(/) {
        #expect(here.contains(compact(line)), "\(line) is not in this file")
      }
    }
  }
}
