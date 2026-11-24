import Foundation
import HCL
import Testing

private struct Config: Equatable {
  let foo: String
  let baz: String
}

extension Config: HCLDecodable {
  static var hclFields: [HCLField<Self>] { [.attribute("foo", \.foo), .attribute("baz", \.baz)] }

  init(from fields: HCLDecodedFields<Self>) {
    foo = fields[\.foo]
    baz = fields[\.baz]
  }
}

/// The copy of hclsimple/testdata in Tests/Vendor.
private let testdata = URL(fileURLWithPath: #filePath)
  .deletingLastPathComponent()
  .appendingPathComponent("../Vendor/hclsimple/testdata")
  .standardized

@Suite struct HCLSimpleTests {
  @Test("Example_nativeSyntax")
  func exampleNativeSyntax() throws {
    let exampleConfig = """

      \tfoo = "bar"
      \tbaz = "boop"
      \t
      """
    let config = try HCLDecoder().decode(
      Config.self, from: Array(exampleConfig.utf8), filename: "example.hcl")
    #expect(config == Config(foo: "bar", baz: "boop"))
  }

  @Test("Example_jsonSyntax")
  func exampleJSONSyntax() throws {
    let exampleConfig = """

      \t{
      \t\t"foo": "bar",
      \t\t"baz": "boop"
      \t}
      \t
      """
    let config = try HCLDecoder().decode(
      Config.self, from: Array(exampleConfig.utf8), filename: "example.json")
    #expect(config == Config(foo: "bar", baz: "boop"))
  }

  @Test("TestDecodeFile")
  func decodeFile() throws {
    let got = try HCLDecoder().decode(
      Config.self, contentsOf: testdata.appendingPathComponent("test.hcl").path)
    #expect(got == Config(foo: "bar", baz: "boop"))
  }
}
