// Each case is a named type with an `hclFields` list. The case IDs are the
// indexes of the cases. The tests only read the schemas, so the types never
// decode.

import HCL
import Testing

/// A type whose schema the tests read, and which never decodes.
private protocol SchemaOnly: HCLDecodable {}

extension SchemaOnly {
  init(from fields: HCLDecodedFields<Self>) {
    preconditionFailure("\(Self.self) is only for its schema")
  }
}

private struct EmptyStruct: SchemaOnly {
  static var hclFields: [HCLField<Self>] { [] }
}

private struct IgnoredField: SchemaOnly {
  var ignored = false
  static var hclFields: [HCLField<Self>] { [] }
}

private struct TwoAttributes: SchemaOnly {
  var attr1 = false
  var attr2 = false
  static var hclFields: [HCLField<Self>] {
    [.attribute("attr2", \.attr2), .attribute("attr1", \.attr1)]
  }
}

private struct OptionalAttribute: SchemaOnly {
  var attr: Bool?
  static var hclFields: [HCLField<Self>] { [.attribute("attr", \.attr)] }
}

private struct EmptyBlock: SchemaOnly {
  var thing = EmptyStruct()
  static var hclFields: [HCLField<Self>] { [.block("thing", \.thing)] }
}

private struct TwoLabels: SchemaOnly {
  var type = ""
  var name = ""
  static var hclFields: [HCLField<Self>] { [.label("type", \.type), .label("name", \.name)] }
}

private struct LabelledBlock: SchemaOnly {
  var thing = TwoLabels()
  static var hclFields: [HCLField<Self>] { [.block("thing", \.thing)] }
}

private struct LabelledBlockList: SchemaOnly {
  var thing: [TwoLabels] = []
  static var hclFields: [HCLField<Self>] { [.block("thing", \.thing)] }
}

private struct OptionalLabelledBlock: SchemaOnly {
  var thing: TwoLabels?
  static var hclFields: [HCLField<Self>] { [.block("thing", \.thing)] }
}

private struct LabelAndAttribute: SchemaOnly {
  var name = ""
  var something = ""
  static var hclFields: [HCLField<Self>] {
    [.label("name", \.name), .attribute("something", \.something)]
  }
}

private struct BlockWithLabelAndAttribute: SchemaOnly {
  var thing = LabelAndAttribute()
  static var hclFields: [HCLField<Self>] { [.block("thing", \.thing)] }
}

private struct OneLabel: SchemaOnly {
  var name = ""
  static var hclFields: [HCLField<Self>] { [.label("name", \.name)] }
}

private struct AttributeAndBlock: SchemaOnly {
  var doodad = ""
  var thing = OneLabel()
  static var hclFields: [HCLField<Self>] {
    [.attribute("doodad", \.doodad), .block("thing", \.thing)]
  }
}

/// A remain field must have a type that can hold a body, so this one is a
/// body.
private struct AttributeAndRemain: SchemaOnly {
  var doodad = ""
  var config: (any HCLBody)?
  static var hclFields: [HCLField<Self>] {
    [.attribute("doodad", \.doodad), .remainingBody(\.config)]
  }
}

private struct ExpressionAttribute: SchemaOnly {
  var expr: (any HCLExpression)?
  static var hclFields: [HCLField<Self>] { [.attribute("expr", \.expr)] }
}

private struct OptionalTag: SchemaOnly {
  var meh = ""
  static var hclFields: [HCLField<Self>] { [.attribute("meh", \.meh, default: "")] }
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
      OptionalAttribute.self,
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
