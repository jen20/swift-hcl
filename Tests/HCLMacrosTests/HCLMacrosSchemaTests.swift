// The cases are those of HCLTests/HCLTypedSchemaTests.swift, which has the
// notes on the cases. The case IDs are the indexes of the cases.

import HCL
import HCLMacros
import Testing

@HCLDecodable
private struct EmptyStruct {}

@HCLDecodable
private struct IgnoredField {
  let ignored = false
}

@HCLDecodable
private struct TwoAttributes {
  @HCLAttribute let attr1: Bool
  @HCLAttribute let attr2: Bool
}

/// Named OptionalAttribute in HCLTests, which here is the name of a macro.
@HCLDecodable
private struct PointerAttribute {
  @HCLAttribute let attr: Bool?
}

@HCLDecodable
private struct EmptyBlock {
  @HCLBlock let thing: EmptyStruct
}

@HCLDecodable
private struct TwoLabels {
  @HCLLabel let type: String
  @HCLLabel let name: String
}

@HCLDecodable
private struct LabelledBlock {
  @HCLBlock let thing: TwoLabels
}

@HCLDecodable
private struct LabelledBlockList {
  @HCLBlock let thing: [TwoLabels]
}

@HCLDecodable
private struct OptionalLabelledBlock {
  @HCLBlock let thing: TwoLabels?
}

@HCLDecodable
private struct LabelAndAttribute {
  @HCLLabel let name: String
  @HCLAttribute let something: String
}

@HCLDecodable
private struct BlockWithLabelAndAttribute {
  @HCLBlock let thing: LabelAndAttribute
}

@HCLDecodable
private struct OneLabel {
  @HCLLabel let name: String
}

@HCLDecodable
private struct AttributeAndBlock {
  @HCLAttribute let doodad: String
  @HCLBlock let thing: OneLabel
}

/// A remain field must have a type that can hold a body, so this one is a
/// body.
@HCLDecodable
private struct AttributeAndRemain {
  @HCLAttribute let doodad: String
  @HCLRemainingBody let config: (any HCLBody)?
}

@HCLDecodable
private struct ExpressionAttribute {
  @HCLAttribute let expr: (any HCLExpression)?
}

@HCLDecodable
private struct OptionalTag {
  @HCLAttribute(default: "") let meh: String
}

private var impliedBodySchemaCases: [(any HCLDecodable.Type, HCLBodySchema, Bool)] {
  [
    (EmptyStruct.self, HCLBodySchema(), false),
    (IgnoredField.self, HCLBodySchema(), false),
    (
      TwoAttributes.self,
      HCLBodySchema(attributes: [
        HCLAttributeSchema(name: "attr1", isRequired: true),
        HCLAttributeSchema(name: "attr2", isRequired: true),
      ]),
      false
    ),
    (
      PointerAttribute.self,
      HCLBodySchema(attributes: [HCLAttributeSchema(name: "attr", isRequired: false)]),
      false
    ),
    (EmptyBlock.self, HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "thing")]), false),
    (
      LabelledBlock.self,
      HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "thing", labelNames: ["type", "name"])]),
      false
    ),
    (
      LabelledBlockList.self,
      HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "thing", labelNames: ["type", "name"])]),
      false
    ),
    (
      OptionalLabelledBlock.self,
      HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "thing", labelNames: ["type", "name"])]),
      false
    ),
    (
      BlockWithLabelAndAttribute.self,
      HCLBodySchema(blocks: [HCLBlockHeaderSchema(type: "thing", labelNames: ["name"])]),
      false
    ),
    (
      AttributeAndBlock.self,
      HCLBodySchema(
        attributes: [HCLAttributeSchema(name: "doodad", isRequired: true)],
        blocks: [HCLBlockHeaderSchema(type: "thing", labelNames: ["name"])]),
      false
    ),
    (
      AttributeAndRemain.self,
      HCLBodySchema(attributes: [HCLAttributeSchema(name: "doodad", isRequired: true)]),
      true
    ),
    (
      ExpressionAttribute.self,
      HCLBodySchema(attributes: [HCLAttributeSchema(name: "expr", isRequired: false)]),
      false
    ),
    (
      OptionalTag.self,
      HCLBodySchema(attributes: [HCLAttributeSchema(name: "meh", isRequired: false)]),
      false
    ),
  ]
}

@Test("TestImpliedBodySchema", arguments: impliedBodySchemaCases.indices)
func impliedBodySchema(index: Int) {
  let (type, wantSchema, wantPartial) = impliedBodySchemaCases[index]
  #expect(type.hclBodySchema == wantSchema)
  #expect(type.hclAllowsOtherContent == wantPartial)
}
