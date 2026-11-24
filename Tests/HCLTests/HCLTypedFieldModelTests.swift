// The field model of a type: it checks the field list once, when it is
// built, and decoding reads it and does not read the field list again.

import Synchronization
import Testing

@testable import HCL

/// A type whose field model the tests build, and which never decodes.
private protocol ModelOnly: HCLDecodable {}

extension ModelOnly {
  init(from fields: HCLDecodedFields<Self>) {
    preconditionFailure("\(Self.self) is only for its field model")
  }
}

private struct TwoRemainFields: ModelOnly {
  var first: any HCLBody
  var second: any HCLBody
  static var hclFields: [HCLField<Self>] { [.remainingBody(\.first), .remainingBody(\.second)] }
}

private struct TwoBodyFields: ModelOnly {
  var first: any HCLBody
  var second: any HCLBody
  static var hclFields: [HCLField<Self>] { [.body(\.first), .body(\.second)] }
}

private struct TwoDefinitionRangeFields: ModelOnly {
  var first: HCLRange
  var second: HCLRange
  static var hclFields: [HCLField<Self>] {
    [.definitionRange(\.first), .definitionRange(\.second)]
  }
}

private struct TwoTypeRangeFields: ModelOnly {
  var first: HCLRange
  var second: HCLRange
  static var hclFields: [HCLField<Self>] { [.typeRange(\.first), .typeRange(\.second)] }
}

/// Each field list with a field that can be there only once, twice.
private var onlyOnceCases: [(any HCLDecodable.Type, String)] {
  [
    (TwoRemainFields.self, "only one remainingBody field is permitted"),
    (TwoBodyFields.self, "only one body field is permitted"),
    (TwoDefinitionRangeFields.self, "only one definitionRange field is permitted"),
    (TwoTypeRangeFields.self, "only one typeRange field is permitted"),
  ]
}

private struct TwoAttributesNamedA: ModelOnly {
  var first: Int
  var second: Int?
  static var hclFields: [HCLField<Self>] {
    [.attribute("a", \.first), .attribute("a", \.second)]
  }
}

private struct TwoBlocksNamedA: ModelOnly {
  var first: [TwoLabels]
  var second: TwoLabels?
  static var hclFields: [HCLField<Self>] { [.block("a", \.first), .block("a", \.second)] }
}

private struct TwoLabels: ModelOnly {
  var type: String
  var name: String
  static var hclFields: [HCLField<Self>] { [.label("type", \.type), .label("name", \.name)] }
}

private struct TwoLabelsNamedA: ModelOnly {
  var first: String
  var second: String
  static var hclFields: [HCLField<Self>] { [.label("a", \.first), .label("a", \.second)] }
}

private struct TwoLabelRangesNamedA: ModelOnly {
  var label: String
  var first: HCLRange
  var second: HCLRange
  static var hclFields: [HCLField<Self>] {
    [.label("a", \.label), .labelRange("a", \.first), .labelRange("a", \.second)]
  }
}

private struct TwoAttributeRangesNamedA: ModelOnly {
  var first: HCLRange
  var second: HCLRange?
  static var hclFields: [HCLField<Self>] {
    [.attributeRange("a", \.first), .attributeRange("a", \.second)]
  }
}

private struct TwoAttributeNameRangesNamedA: ModelOnly {
  var first: HCLRange
  var second: HCLRange?
  static var hclFields: [HCLField<Self>] {
    [.attributeNameRange("a", \.first), .attributeNameRange("a", \.second)]
  }
}

private struct TwoAttributeValueRangesNamedA: ModelOnly {
  var first: HCLRange
  var second: HCLRange?
  static var hclFields: [HCLField<Self>] {
    [.attributeValueRange("a", \.first), .attributeValueRange("a", \.second)]
  }
}

/// Each field list with two fields of a kind with the same name.
private var sameNameCases: [(any HCLDecodable.Type, String)] {
  [
    (TwoAttributesNamedA.self, #"more than one attribute field is named "a""#),
    (TwoBlocksNamedA.self, #"more than one block field is named "a""#),
    (TwoLabelsNamedA.self, #"more than one label field is named "a""#),
    (TwoLabelRangesNamedA.self, #"more than one labelRange field is named "a""#),
    (TwoAttributeRangesNamedA.self, #"more than one attributeRange field is named "a""#),
    (TwoAttributeNameRangesNamedA.self, #"more than one attributeNameRange field is named "a""#),
    (TwoAttributeValueRangesNamedA.self, #"more than one attributeValueRange field is named "a""#),
  ]
}

/// A type with a block whose type has an invalid field list.
private struct HoldsInvalidBlock: ModelOnly {
  var inner: TwoRemainFields?
  static var hclFields: [HCLField<Self>] { [.block("inner", \.inner)] }
}

/// The number of times that the tests read the fields of `Counted` and
/// `CountedChild`.
private let countedReads = Atomic(0)
private let countedChildReads = Atomic(0)

private struct Counted: HCLDecodable {
  let name: String
  let children: [CountedChild]

  static var hclFields: [HCLField<Self>] {
    countedReads.add(1, ordering: .relaxed)
    return [.attribute("name", \.name), .block("child", \.children)]
  }

  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
    children = fields[\.children]
  }
}

private struct CountedChild: HCLDecodable {
  let name: String

  static var hclFields: [HCLField<Self>] {
    countedChildReads.add(1, ordering: .relaxed)
    return [.label("name", \.name)]
  }

  init(from fields: HCLDecodedFields<Self>) {
    name = fields[\.name]
  }
}

private func parse(_ source: String) -> any HCLBody {
  let (file, diagnostics) = HCLSyntax.parseConfiguration(Array(source.utf8), filename: "test.hcl")
    .pair
  #expect(diagnostics.isEmpty, "\(diagnostics)")
  return file.body
}

private func fieldListError(of type: any HCLDecodable.Type) -> HCLTyped.FieldListError? {
  do {
    _ = try HCLTyped.anyFieldModel(for: type)
    return nil
  } catch {
    return error
  }
}

@Suite struct HCLTypedFieldModelTests {
  @Test(arguments: onlyOnceCases.indices)
  func fieldThatCanBeThereOnlyOnceIsThereTwice(index: Int) {
    let (type, message) = onlyOnceCases[index]
    #expect(fieldListError(of: type) == HCLTyped.FieldListError(type, message))
  }

  @Test(arguments: sameNameCases.indices)
  func twoFieldsOfAKindHaveTheSameName(index: Int) {
    let (type, message) = sameNameCases[index]
    #expect(fieldListError(of: type) == HCLTyped.FieldListError(type, message))
  }

  @Test func blockTypeWithInvalidFieldListFailsTheSchema() {
    #expect(
      throws: HCLTyped.FieldListError(
        TwoRemainFields.self, "only one remainingBody field is permitted")
    ) {
      try HCLTyped.fieldModel(for: HoldsInvalidBlock.self).schema()
    }
  }

  @Test func decodingReadsTheFieldsOfEachTypeOnce() {
    let body = parse(
      """
      name = "a"
      child "b" {}
      child "c" {}
      child "d" {}
      """)
    for _ in 0..<3 {
      let (value, diagnostics) = HCLDecoder().decode(Counted.self, from: body).pair
      #expect(!diagnostics.hasErrors)
      #expect(value?.children.map(\.name) == ["b", "c", "d"])
    }
    #expect(
      Counted.hclBodySchema.blocks == [HCLBlockHeaderSchema(type: "child", labelNames: ["name"])])

    #expect(countedReads.load(ordering: .relaxed) == 1)
    #expect(countedChildReads.load(ordering: .relaxed) == 1)
  }

  @Test func validFieldListBuilds() {
    #expect(fieldListError(of: TwoLabels.self) == nil)
  }
}
