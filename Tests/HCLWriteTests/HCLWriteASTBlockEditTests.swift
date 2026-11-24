import Testing

// Internal declaration used: HCLWrite.format(_: TokenSequence), through
// formattedTokens, because the tests format the tokens of the file in
// place before they compare them.
@testable import HCLWrite

struct SetTypeCase: Sendable, CustomTestStringConvertible {
  var id: String
  var src: String
  var oldTypeName: String
  var newTypeName: String
  var labels: [String]
  var want: [TokenFixture]
  var testDescription: String { id }
}

struct SetLabelsCase: Sendable, CustomTestStringConvertible {
  var id: String
  var src: String
  var typeName: String
  var oldLabels: [String]
  var newLabels: [String]
  var want: [TokenFixture]
  var testDescription: String { id }
}

@Suite struct HCLWriteASTBlockEditTests {
  @Test("TestBlockSetType_buildTokens", arguments: setTypeBuildTokensCases)
  func setTypeBuildTokens(_ test: SetTypeCase) throws {
    let file = try mustParseConfig(test.src)
    let block = try #require(
      file.body.firstBlock(type: test.oldTypeName, labels: test.labels))
    block.type = test.newTypeName
    #expect(describe(formattedTokens(file)) == describe(test.want))
  }

  @Test("TestBlockSetType")
  func setType() {
    let block = HCLWrite.Block(type: "foo", labels: [])
    block.type = "bar"
    #expect(block.type == "bar")
  }

  @Test("TestBlockSetLabels", arguments: setLabelsCases)
  func setLabels(_ test: SetLabelsCase) throws {
    let file = try mustParseConfig(test.src)
    let block = try #require(
      file.body.firstBlock(type: test.typeName, labels: test.oldLabels))
    block.labels = test.newLabels
    #expect(describe(formattedTokens(file)) == describe(test.want))
  }
}
