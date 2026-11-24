import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

/// An error that a macro reports.
enum MacroDiagnostic: DiagnosticMessage {
  case notStruct(macro: String)
  case propertyWithoutValue(macro: String)
  case twoFieldMacros
  case notProperty(macro: String)
  case typeProperty(macro: String)
  case severalProperties(macro: String)
  case constantWithValue(macro: String)
  case readOnlyProperty(macro: String)

  var message: String {
    switch self {
    case .notStruct(let macro):
      "@\(macro) applies only to a struct"
    case .propertyWithoutValue(let macro):
      "@\(macro) sets only properties with a field macro; give this property a value"
    case .twoFieldMacros:
      "A property can have only one field macro"
    case .notProperty(let macro):
      "@\(macro) applies only to a property"
    case .typeProperty(let macro):
      "@\(macro) applies only to an instance property"
    case .severalProperties(let macro):
      "@\(macro) applies only to a single property"
    case .constantWithValue(let macro):
      "@\(macro) cannot decode a 'let' property that has a value"
    case .readOnlyProperty(let macro):
      "@\(macro) applies only to a property that can be set"
    }
  }

  var severity: DiagnosticSeverity { .error }

  var diagnosticID: MessageID {
    let id =
      switch self {
      case .notStruct: "notStruct"
      case .propertyWithoutValue: "propertyWithoutValue"
      case .twoFieldMacros: "twoFieldMacros"
      case .notProperty: "notProperty"
      case .typeProperty: "typeProperty"
      case .severalProperties: "severalProperties"
      case .constantWithValue: "constantWithValue"
      case .readOnlyProperty: "readOnlyProperty"
      }
    return MessageID(domain: "HCLMacros", id: id)
  }
}

/// A change of the source that corrects an error.
enum MacroFixIt: String, FixItMessage {
  case useVariable

  var message: String {
    switch self {
    case .useVariable: "Change 'let' to 'var'"
    }
  }

  var fixItID: MessageID { MessageID(domain: "HCLMacros", id: rawValue) }
}

extension MacroExpansionContext {
  func diagnose(
    _ diagnostic: MacroDiagnostic, at node: some SyntaxProtocol, fixIts: [FixIt] = []
  ) {
    diagnose(Diagnostic(node: node, message: diagnostic, fixIts: fixIts))
  }
}
