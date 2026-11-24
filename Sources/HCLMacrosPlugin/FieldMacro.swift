import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

/// A field macro, the `HCLField` factory that it calls, and how it takes a
/// name.
struct FieldMacroKind: Sendable {
  enum Name: Sendable {
    /// The macro takes no name.
    case none
    /// The macro takes a name, and the name of the property is the default.
    case optional
    /// The macro must have a name.
    case required
  }

  var factory: String
  var name: Name
  /// Whether the factory takes a default, for a missing attribute.
  var takesDefault = false

  /// The field macros by the name of the attribute.
  static let all: [String: FieldMacroKind] = [
    "HCLAttribute": .init(factory: "attribute", name: .optional, takesDefault: true),
    "HCLBlock": .init(factory: "block", name: .optional),
    "HCLLabel": .init(factory: "label", name: .optional),
    "HCLRemainingBody": .init(factory: "remainingBody", name: .none),
    "HCLBody": .init(factory: "body", name: .none),
    "HCLDefinitionRange": .init(factory: "definitionRange", name: .none),
    "HCLTypeRange": .init(factory: "typeRange", name: .none),
    "HCLLabelRange": .init(factory: "labelRange", name: .required),
    "HCLAttributeRange": .init(factory: "attributeRange", name: .required),
    "HCLAttributeNameRange": .init(factory: "attributeNameRange", name: .required),
    "HCLAttributeValueRange": .init(factory: "attributeValueRange", name: .required),
  ]

  /// The field macro of an attribute, or `nil` if the attribute is not one.
  /// The attribute can name the module, as `@HCLMacros.HCLBlock`.
  static func of(_ attribute: AttributeSyntax) -> (name: String, kind: FieldMacroKind)? {
    let name: String
    if let type = attribute.attributeName.as(IdentifierTypeSyntax.self) {
      name = type.name.text
    } else if let type = attribute.attributeName.as(MemberTypeSyntax.self),
      type.baseType.trimmedDescription == "HCLMacros"
    {
      name = type.name.text
    } else {
      return nil
    }
    return all[name].map { (name, $0) }
  }
}

/// The field macros. They write nothing: `@HCLDecodable` reads them. Each
/// one checks the property that it is on.
public struct HCLFieldMacro: PeerMacro {
  /// Checks the property and writes no peers.
  public static func expansion(
    of node: AttributeSyntax,
    providingPeersOf declaration: some DeclSyntaxProtocol,
    in context: some MacroExpansionContext
  ) throws -> [DeclSyntax] {
    guard let (macro, _) = FieldMacroKind.of(node) else { return [] }
    guard let variable = declaration.as(VariableDeclSyntax.self) else {
      context.diagnose(.notProperty(macro: macro), at: node)
      return []
    }
    if case .failure(let problem) = variable.decodableProperty(macro: macro) {
      context.diagnose(problem.diagnostic, at: problem.node, fixIts: problem.fixIts)
    }
    return []
  }
}

/// Why a field macro cannot be on a property.
struct PropertyProblem: Error {
  var diagnostic: MacroDiagnostic
  var node: Syntax
  var fixIts: [FixIt] = []
}

extension VariableDeclSyntax {
  /// The name of the property, if a field macro can be on it.
  func decodableProperty(macro: String) -> Result<TokenSyntax, PropertyProblem> {
    if isTypeProperty {
      return .failure(.init(diagnostic: .typeProperty(macro: macro), node: Syntax(self)))
    }
    guard bindings.count == 1, let binding = bindings.first,
      let pattern = binding.pattern.as(IdentifierPatternSyntax.self)
    else {
      return .failure(.init(diagnostic: .severalProperties(macro: macro), node: Syntax(self)))
    }
    // init(from:) cannot set a `let` that has a value.
    if bindingSpecifier.tokenKind == .keyword(.let), let value = binding.initializer {
      let corrected = with(
        \.bindingSpecifier,
        .keyword(
          .var, leadingTrivia: bindingSpecifier.leadingTrivia,
          trailingTrivia: bindingSpecifier.trailingTrivia))
      let fixIt = FixIt.replace(
        message: MacroFixIt.useVariable, oldNode: self, newNode: corrected)
      return .failure(
        .init(
          diagnostic: .constantWithValue(macro: macro), node: Syntax(value), fixIts: [fixIt]))
    }
    if case .getter = binding.accessorBlock?.accessors {
      return .failure(.init(diagnostic: .readOnlyProperty(macro: macro), node: Syntax(self)))
    }
    return .success(pattern.identifier.trimmed)
  }

  var isTypeProperty: Bool {
    modifiers.contains {
      $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.class)
    }
  }

  /// The field macros on the property.
  var fieldMacros: [(attribute: AttributeSyntax, name: String, kind: FieldMacroKind)] {
    attributes.compactMap { element in
      guard let attribute = element.as(AttributeSyntax.self),
        let (name, kind) = FieldMacroKind.of(attribute)
      else { return nil }
      return (attribute, name, kind)
    }
  }

  /// Whether the property has storage: it has no accessors other than
  /// observers.
  var isStored: Bool {
    bindings.allSatisfy { binding in
      switch binding.accessorBlock?.accessors {
      case nil: true
      case .getter: false
      case .accessors(let accessors):
        accessors.allSatisfy {
          $0.accessorSpecifier.tokenKind == .keyword(.willSet)
            || $0.accessorSpecifier.tokenKind == .keyword(.didSet)
        }
      }
    }
  }

  /// Whether a stored property has a value without an initializer that
  /// sets it: it has a value, or it is an optional `var`, which starts as
  /// nil.
  var hasDefaultValue: Bool {
    bindings.allSatisfy { binding in
      if binding.initializer != nil { return true }
      guard bindingSpecifier.tokenKind == .keyword(.var), let type = binding.typeAnnotation?.type
      else { return false }
      return type.is(OptionalTypeSyntax.self)
        || type.is(ImplicitlyUnwrappedOptionalTypeSyntax.self)
        || type.as(IdentifierTypeSyntax.self)?.name.text == "Optional"
    }
  }
}
