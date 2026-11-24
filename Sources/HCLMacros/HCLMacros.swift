// Each type lists its fields in `hclFields` (HCLDecodable.swift) and reads
// them in `init(from:)`. These macros generate both from attributes on stored
// properties.
//
// The macros are declarations only. The HCLMacrosPlugin target expands them,
// and it is the only target that depends on swift-syntax.

import HCL

/// Generates `HCLDecodable` conformance for a struct by synthesizing
/// `hclFields` from the field macros attached to its stored properties, in
/// declaration order, and `init(from:)`, which sets each of those
/// properties from the decoder.
///
/// The properties can be `let` or `var`. A `let` with a field macro cannot
/// have a value, because no initializer can set it. Give the default of an
/// attribute as `@HCLAttribute(default:)`. For a `var`, the value of the
/// property is the default.
///
/// ```swift
/// @HCLDecodable
/// struct Service {
///   @HCLLabel let name: String
///   @HCLAttribute let port: Int?
///   @HCLAttribute(default: 1) let replicas: Int
///   @HCLBlock("listener") let listeners: [Listener]
/// }
/// ```
///
/// Stored properties without a field macro are omitted from decoding, and
/// must have a value or be an optional `var`. If the struct writes its own
/// `init(from:)`, the macro does not generate one. The struct keeps its
/// memberwise initializer.
@attached(extension, conformances: HCLDecodable, names: named(hclFields), named(init(from:)))
public macro HCLDecodable() =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLDecodableMacro")

/// Generates `HCLCodable` conformance for a struct, which both decodes and
/// encodes. It writes the same members as `@HCLDecodable`, with a list of
/// `HCLCodableField` values. So the value of each attribute must be
/// `Encodable` as well as `Decodable`, and the type of each block must be
/// `HCLCodable`, or the struct does not compile.
///
/// ```swift
/// @HCLCodable
/// struct Listener {
///   @HCLAttribute let port: Int
/// }
/// ```
@attached(extension, conformances: HCLCodable, names: named(hclFields), named(init(from:)))
public macro HCLCodable() =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLCodableMacro")

/// Decodes an attribute with the name of the property.
///
/// The attribute is required, unless the property is an optional or has a
/// value, which is then the default.
@attached(peer)
public macro HCLAttribute() =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLFieldMacro")

/// Decodes an attribute with the given name.
///
/// The attribute is required, unless the property is an optional or has a
/// value, which is then the default.
@attached(peer)
public macro HCLAttribute(_ name: String) =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLFieldMacro")

/// Decodes an attribute with the name of the property, and gives the
/// property a default if the body does not have the attribute.
@attached(peer)
public macro HCLAttribute<Value>(default: Value) =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLFieldMacro")

/// Decodes an attribute with the given name, and gives the property a
/// default if the body does not have the attribute.
@attached(peer)
public macro HCLAttribute<Value>(_ name: String, default: Value) =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLFieldMacro")

/// Decodes the blocks whose type is the name of the property.
///
/// The property can be an `HCLDecodable` type, an optional, an array, or an
/// `HCLBlockList`. For a type that contains a list of itself, use an
/// `HCLBlockList`, which releases a deeply nested value without a stack
/// overflow.
@attached(peer)
public macro HCLBlock() =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLFieldMacro")

/// Decodes the blocks of the given type.
///
/// The property can be an `HCLDecodable` type, an optional, an array, or an
/// `HCLBlockList`. For a type that contains a list of itself, use an
/// `HCLBlockList`, which releases a deeply nested value without a stack
/// overflow.
@attached(peer)
public macro HCLBlock(_ type: String) =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLFieldMacro")

/// Decodes a label of the block, with the name of the property. The labels
/// are in the order of the properties.
@attached(peer)
public macro HCLLabel() =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLFieldMacro")

/// Decodes a label of the block, with the given name. The labels are in the
/// order of the properties.
@attached(peer)
public macro HCLLabel(_ name: String) =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLFieldMacro")

/// Decodes the content of the body that the other properties do not hold.
/// Without this macro, other content is an error.
@attached(peer)
public macro HCLRemainingBody() =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLFieldMacro")

/// Decodes the whole body.
@attached(peer)
public macro HCLBody() =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLFieldMacro")

/// Holds the source range of the header of the block.
@attached(peer)
public macro HCLDefinitionRange() =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLFieldMacro")

/// Holds the source range of the type name of the block.
@attached(peer)
public macro HCLTypeRange() =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLFieldMacro")

/// Holds the source range of the label with the given name.
@attached(peer)
public macro HCLLabelRange(_ name: String) =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLFieldMacro")

/// Holds the source range of the attribute with the given name.
@attached(peer)
public macro HCLAttributeRange(_ name: String) =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLFieldMacro")

/// Holds the source range of the name of the attribute with the given name.
@attached(peer)
public macro HCLAttributeNameRange(_ name: String) =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLFieldMacro")

/// Holds the source range of the expression of the attribute with the given
/// name.
@attached(peer)
public macro HCLAttributeValueRange(_ name: String) =
  #externalMacro(module: "HCLMacrosPlugin", type: "HCLFieldMacro")
