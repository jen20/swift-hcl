import HCL

let dynamicBlockHeaderSchema = HCLBlockHeaderSchema(type: "dynamic", labelNames: ["type"])

let dynamicBlockBodySchemaLabels = HCLBodySchema(
  attributes: [
    HCLAttributeSchema(name: "for_each", isRequired: true),
    HCLAttributeSchema(name: "iterator", isRequired: false),
    HCLAttributeSchema(name: "labels", isRequired: true),
  ],
  blocks: [HCLBlockHeaderSchema(type: "content")])

let dynamicBlockBodySchemaNoLabels = HCLBodySchema(
  attributes: [
    HCLAttributeSchema(name: "for_each", isRequired: true),
    HCLAttributeSchema(name: "iterator", isRequired: false),
  ],
  blocks: [HCLBlockHeaderSchema(type: "content")])
