import HCLWrite
import Testing

private let itemForCases: [(name: String, source: String, key: String, want: Bool)] = [
  ("identifier", #"a = { hat = "derby" }"#, "hat", true),
  ("quoted", #"a = { "hat" = "derby" }"#, "hat", true),
  ("quoted with escape", #"a = { "h\u0061t" = "derby" }"#, "hat", true),
  ("quoted with space", #"a = { "a hat" = "derby" }"#, "a hat", true),
  ("quoted no match", #"a = { "hat" = "derby" }"#, "cat", false),
  ("interpolated", #"a = { "${hat}" = "derby" }"#, "hat", false),
  ("escaped template", #"a = { "$${hat}" = "derby" }"#, "${hat}", true),
  ("parenthesized", #"a = { (hat) = "derby" }"#, "hat", false),
  ("traversal", #"a = { hat.band = "derby" }"#, "hat", false),
  ("later quoted item", #"a = { cat = "calico", "hat" = "derby" }"#, "hat", true),
  ("missing key", #"a = { cat = "calico" }"#, "hat", false),
]

private func object(_ source: String) throws -> HCLWrite.ObjectConstructorExpression {
  let file = try mustParseConfig(source)
  let attribute = try #require(file.body.attribute(named: "a"))
  return try #require(attribute.expression.objectConstructor)
}

@Suite struct HCLWriteASTObjectConsExprTests {
  @Test("TestObjectConsExprItemFor", arguments: itemForCases)
  func itemFor(_ test: (name: String, source: String, key: String, want: Bool)) throws {
    let object = try object(test.source + "\n")
    #expect((object.item(for: test.key) != nil) == test.want)
  }

  @Test("TestObjectConsExprItemFor_quotedKey")
  func itemForQuotedKey() throws {
    let object = try object("a = { \"hat\" = \"derby\" }\n")
    #expect(object.item(for: "hat") != nil)
  }

  // The other reads of an object, checked against Go HCL.
  @Test func reads() throws {
    let object = try object("a = { hat = \"derby\", \"bat\" = cricket, (cat) = 1 }\n")
    #expect(object.items.count == 3)
    let value = try #require(object.value(for: "hat"))
    #expect(text(value.tokens) == #" "derby""#)
    guard case .string("derby") = value.kind else {
      Issue.record("the value is not the string literal")
      return
    }
    #expect(object.value(for: "cat") == nil)
    let bat = try #require(object.item(for: "bat"))
    #expect(bat.key.name == "bat")
    #expect(text(bat.key.tokens) == #" "bat""#)
    #expect(bat.value.variables.count == 1)
  }
}
