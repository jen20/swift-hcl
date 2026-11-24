// The macros look only at syntax. They write the `hclFields` list and the
// `init(from:)` that reads the fields. The overloads of the `HCLField`
// factories then check the type of each property.

import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

/// Writes the `HCLDecodable` conformance of a struct: `hclFields`, and
/// `init(from:)` if the struct does not have it.
///
/// The members go in an extension, not in the struct, so that the struct
/// keeps its memberwise initializer.
public struct HCLDecodableMacro: ExtensionMacro {
  /// Writes the extension with `hclFields` and, if needed, `init(from:)`.
  public static func expansion(
    of node: AttributeSyntax,
    attachedTo declaration: some DeclGroupSyntax,
    providingExtensionsOf type: some TypeSyntaxProtocol,
    conformingTo protocols: [TypeSyntax],
    in context: some MacroExpansionContext
  ) throws -> [ExtensionDeclSyntax] {
    let conformance = Conformance(macro: "HCLDecodable", fieldType: "HCL.HCLField<Self>")
    return try conformance.expand(
      node, on: declaration, type: type, isWritten: !protocols.isEmpty, in: context)
  }
}

/// Writes the `HCLCodable` conformance of a struct. It is the same as that
/// of `HCLDecodableMacro`, with fields that also encode.
public struct HCLCodableMacro: ExtensionMacro {
  /// Writes the extension with `hclFields` and, if needed, `init(from:)`.
  public static func expansion(
    of node: AttributeSyntax,
    attachedTo declaration: some DeclGroupSyntax,
    providingExtensionsOf type: some TypeSyntaxProtocol,
    conformingTo protocols: [TypeSyntax],
    in context: some MacroExpansionContext
  ) throws -> [ExtensionDeclSyntax] {
    let conformance = Conformance(macro: "HCLCodable", fieldType: "HCL.HCLCodableField<Self>")
    return try conformance.expand(
      node, on: declaration, type: type, isWritten: !protocols.isEmpty, in: context)
  }
}

/// The expansion of the conformance macros, which write the same members
/// for different protocols.
private struct Conformance {
  /// The name of the macro, which is also the name of the protocol.
  let macro: String
  /// The type of the fields in `hclFields`.
  let fieldType: TypeSyntax

  /// A property with a field macro.
  private struct Field {
    let property: TokenSyntax
    /// The call of the `HCLField` factory.
    let factory: ExprSyntax
  }

  /// The extension with the members, or nothing if a property has an error.
  func expand(
    _ node: AttributeSyntax, on declaration: some DeclGroupSyntax, type: some TypeSyntaxProtocol,
    isWritten: Bool, in context: some MacroExpansionContext
  ) throws -> [ExtensionDeclSyntax] {
    guard let structure = declaration.as(StructDeclSyntax.self) else {
      context.diagnose(.notStruct(macro: macro), at: node)
      return []
    }
    guard let fields = fields(of: structure, in: context) else { return [] }

    let access = structure.memberAccess
    let inheritance: SyntaxNodeString = isWritten ? ": HCL.\(raw: macro)" : ""
    let list = ArrayExprSyntax(
      rightSquare: .rightSquareToken(leadingTrivia: fields.isEmpty ? [] : .newline)
    ) {
      for field in fields {
        ArrayElementSyntax(
          leadingTrivia: .newline, expression: field.factory, trailingComma: .commaToken())
      }
    }
    let hasDecoderInitializer = structure.memberBlock.members.contains {
      $0.decl.as(InitializerDeclSyntax.self)?.isDecoderInitializer ?? false
    }
    return [
      try ExtensionDeclSyntax("extension \(type.trimmed)\(inheritance)") {
        try VariableDeclSyntax("\(access)static var hclFields: [\(fieldType)]") { list }
        if !hasDecoderInitializer {
          try InitializerDeclSyntax("\(access)init(from fields: HCL.HCLDecodedFields<Self>)") {
            for field in fields {
              "self.\(field.property) = fields[\\.\(field.property)]"
            }
          }
          .with(\.leadingTrivia, .newlines(2))
        }
      }
    ]
  }

  /// The fields of the struct, or `nil` if a property has an error.
  private func fields(of structure: StructDeclSyntax, in context: some MacroExpansionContext)
    -> [Field]?
  {
    var fields: [Field] = []
    var isValid = true
    for member in structure.memberBlock.members {
      guard let variable = member.decl.as(VariableDeclSyntax.self), !variable.isTypeProperty
      else { continue }
      let macros = variable.fieldMacros
      guard let fieldMacro = macros.first else {
        // init(from:) sets only the properties with field macros.
        if variable.isStored && !variable.hasDefaultValue {
          context.diagnose(.propertyWithoutValue(macro: macro), at: variable)
          isValid = false
        }
        continue
      }
      if macros.count > 1 {
        context.diagnose(.twoFieldMacros, at: macros[1].attribute)
        isValid = false
        continue
      }
      // HCLFieldMacro reports the problems with the property.
      guard let property = try? variable.decodableProperty(macro: fieldMacro.name).get(),
        let factory = factory(
          fieldMacro.kind, fieldMacro.attribute, property: property,
          value: variable.bindings.first?.initializer?.value)
      else {
        isValid = false
        continue
      }
      fields.append(Field(property: property, factory: factory))
    }
    return isValid ? fields : nil
  }

  /// The call of the `HCLField` factory of a field macro, or `nil` if the
  /// macro has no name but needs one, which the compiler reports.
  private func factory(
    _ kind: FieldMacroKind, _ attribute: AttributeSyntax, property: TokenSyntax, value: ExprSyntax?
  ) -> ExprSyntax? {
    let given = attribute.arguments?.as(LabeledExprListSyntax.self) ?? []
    let givenName = given.first { $0.label == nil }?.expression
    let givenDefault = given.first { $0.label?.text == "default" }?.expression

    var name: ExprSyntax?
    switch kind.name {
    case .none: break
    case .optional:
      // The name of the property, without backticks.
      name =
        givenName
        ?? ExprSyntax(
          StringLiteralExprSyntax(content: property.identifier?.name ?? property.text))
    case .required:
      guard let givenName else { return nil }
      name = givenName
    }
    // The value of a `var` is the default, unless the macro gives one.
    let defaultValue = kind.takesDefault ? givenDefault ?? value : nil

    let arguments = LabeledExprListSyntax {
      if let name { LabeledExprSyntax(expression: name.trimmed) }
      LabeledExprSyntax(expression: "\\.\(property)" as ExprSyntax)
      if let defaultValue {
        LabeledExprSyntax(label: "default", expression: defaultValue.trimmed)
      }
    }
    return ".\(raw: kind.factory)(\(arguments))"
  }
}

extension InitializerDeclSyntax {
  /// Whether this is `init(from:)` with the decoded fields, which the macro
  /// writes if the struct does not have it.
  fileprivate var isDecoderInitializer: Bool {
    let parameters = signature.parameterClause.parameters
    guard parameters.count == 1, let parameter = parameters.first else { return false }
    return parameter.firstName.text == "from"
      && parameter.type.isDecodedFields
  }
}

extension TypeSyntax {
  /// Whether this is `HCLDecodedFields` or `HCL.HCLDecodedFields`, with or
  /// without generic arguments, and with any attributes or specifiers.
  fileprivate var isDecodedFields: Bool {
    if let type = self.as(AttributedTypeSyntax.self) { return type.baseType.isDecodedFields }
    if let type = self.as(MemberTypeSyntax.self) {
      return type.name.identifier?.name == "HCLDecodedFields"
        && type.baseType.as(IdentifierTypeSyntax.self)?.name.identifier?.name == "HCL"
    }
    return self.as(IdentifierTypeSyntax.self)?.name.identifier?.name == "HCLDecodedFields"
  }
}

extension StructDeclSyntax {
  /// The access modifier of the members, which must be as visible as the
  /// struct to satisfy the protocol.
  fileprivate var memberAccess: DeclModifierListSyntax {
    for modifier in modifiers {
      switch modifier.name.tokenKind {
      case .keyword(.public), .keyword(.open):
        return [DeclModifierSyntax(name: .keyword(.public, trailingTrivia: .space))]
      case .keyword(.package):
        return [DeclModifierSyntax(name: .keyword(.package, trailingTrivia: .space))]
      default: continue
      }
    }
    return []
  }
}
