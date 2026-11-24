// The code that the macros write, and the errors that they
// report. HCLMacrosTests checks that the code decodes as Go HCL does.

import HCLMacrosPlugin
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacros
import SwiftSyntaxMacrosGenericTestSupport
import Testing

private let fieldMacros = [
  "HCLAttribute", "HCLBlock", "HCLLabel", "HCLRemainingBody", "HCLBody", "HCLDefinitionRange",
  "HCLTypeRange",
  "HCLLabelRange", "HCLAttributeRange", "HCLAttributeNameRange", "HCLAttributeValueRange",
]

private let macroSpecs: [String: MacroSpec] =
  [
    "HCLDecodable": MacroSpec(type: HCLDecodableMacro.self, conformances: ["HCLDecodable"]),
    "HCLCodable": MacroSpec(type: HCLCodableMacro.self, conformances: ["HCLCodable"]),
  ]
  .merging(fieldMacros.map { ($0, MacroSpec(type: HCLFieldMacro.self)) }) { $1 }

private func assertExpansion(
  _ source: String, _ expanded: String, diagnostics: [DiagnosticSpec] = [],
  sourceLocation: SourceLocation = #_sourceLocation
) {
  assertMacroExpansion(
    source, expandedSource: expanded, diagnostics: diagnostics, macroSpecs: macroSpecs,
    indentationWidth: .spaces(2)
  ) { failure in
    Issue.record(Comment(rawValue: failure.message), sourceLocation: sourceLocation)
  }
}

@Suite struct HCLMacrosPluginTests {
  @Test func writesFieldsInOrder() {
    assertExpansion(
      """
      @HCLDecodable
      public struct Service {
        @HCLLabel let name: String
        @HCLAttribute("listen_port") let port: Int?
        @HCLAttribute var `default` = false
        @HCLAttribute("count", default: 1) let replicas: Int
        @HCLBlock("listener") let listeners: [Listener]
        @HCLRemainingBody let rest: (any HCLBody)?
        @HCLDefinitionRange let definitionRange: HCLRange
        @HCLAttributeRange("listen_port") let portRange: HCLRange?
        let ignored = 0
        var optional: Int?
        static let other = 1
      }
      """,
      """
      public struct Service {
        let name: String
        let port: Int?
        var `default` = false
        let replicas: Int
        let listeners: [Listener]
        let rest: (any HCLBody)?
        let definitionRange: HCLRange
        let portRange: HCLRange?
        let ignored = 0
        var optional: Int?
        static let other = 1
      }

      extension Service: HCL.HCLDecodable {
        public static var hclFields: [HCL.HCLField<Self>] {
          [
            .label("name", \\.name),
            .attribute("listen_port", \\.port),
            .attribute("default", \\.`default`, default: false),
            .attribute("count", \\.replicas, default: 1),
            .block("listener", \\.listeners),
            .remainingBody(\\.rest),
            .definitionRange(\\.definitionRange),
            .attributeRange("listen_port", \\.portRange),
          ]
        }

        public init(from fields: HCL.HCLDecodedFields<Self>) {
          self.name = fields[\\.name]
          self.port = fields[\\.port]
          self.`default` = fields[\\.`default`]
          self.replicas = fields[\\.replicas]
          self.listeners = fields[\\.listeners]
          self.rest = fields[\\.rest]
          self.definitionRange = fields[\\.definitionRange]
          self.portRange = fields[\\.portRange]
        }
      }
      """)
  }

  @Test func keepsOtherInitializers() {
    assertExpansion(
      """
      @HCLDecodable
      struct Named {
        @HCLAttribute let name: String
        init(name: String) { self.name = name }
      }
      """,
      """
      struct Named {
        let name: String
        init(name: String) { self.name = name }
      }

      extension Named: HCL.HCLDecodable {
        static var hclFields: [HCL.HCLField<Self>] {
          [
            .attribute("name", \\.name),
          ]
        }

        init(from fields: HCL.HCLDecodedFields<Self>) {
          self.name = fields[\\.name]
        }
      }
      """)
  }

  @Test func ownDecoderInit() {
    assertExpansion(
      """
      @HCLDecodable
      struct Named {
        @HCLAttribute let name: String
        init(from fields: HCLDecodedFields<Self>) { name = fields[\\.name] }
      }
      """,
      """
      struct Named {
        let name: String
        init(from fields: HCLDecodedFields<Self>) { name = fields[\\.name] }
      }

      extension Named: HCL.HCLDecodable {
        static var hclFields: [HCL.HCLField<Self>] {
          [
            .attribute("name", \\.name),
          ]
        }
      }
      """)
  }

  /// An initializer from another type, whose name contains the name of the
  /// decoded fields, does not replace the one that the macro writes.
  @Test func initFromAnotherType() {
    assertExpansion(
      """
      @HCLDecodable
      struct Named {
        @HCLAttribute let name: String
        init(from fields: CachedHCLDecodedFields) { name = fields.name }
      }
      """,
      """
      struct Named {
        let name: String
        init(from fields: CachedHCLDecodedFields) { name = fields.name }
      }

      extension Named: HCL.HCLDecodable {
        static var hclFields: [HCL.HCLField<Self>] {
          [
            .attribute("name", \\.name),
          ]
        }

        init(from fields: HCL.HCLDecodedFields<Self>) {
          self.name = fields[\\.name]
        }
      }
      """)
  }

  @Test func ownQualifiedDecoderInit() {
    assertExpansion(
      """
      @HCLDecodable
      struct Named {
        init(from fields: borrowing HCL.HCLDecodedFields<Self>) {}
      }
      """,
      """
      struct Named {
        init(from fields: borrowing HCL.HCLDecodedFields<Self>) {}
      }

      extension Named: HCL.HCLDecodable {
        static var hclFields: [HCL.HCLField<Self>] {
          []
        }
      }
      """)
  }

  @Test func noFields() {
    assertExpansion(
      "@HCLDecodable struct Empty {}",
      """
      struct Empty {}

      extension Empty: HCL.HCLDecodable {
        static var hclFields: [HCL.HCLField<Self>] {
          []
        }

        init(from fields: HCL.HCLDecodedFields<Self>) {
        }
      }
      """)
  }

  /// `@HCLCodable` writes the same members, with fields that also encode.
  @Test func codable() {
    assertExpansion(
      """
      @HCLCodable
      struct Listener {
        @HCLAttribute let port: Int
      }
      """,
      """
      struct Listener {
        let port: Int
      }

      extension Listener: HCL.HCLCodable {
        static var hclFields: [HCL.HCLCodableField<Self>] {
          [
            .attribute("port", \\.port),
          ]
        }

        init(from fields: HCL.HCLDecodedFields<Self>) {
          self.port = fields[\\.port]
        }
      }
      """)
  }

  @Test func codableOnlyStruct() {
    assertExpansion(
      "@HCLCodable enum Thing {}", "enum Thing {}",
      diagnostics: [
        DiagnosticSpec(message: "@HCLCodable applies only to a struct", line: 1, column: 1)
      ])
  }

  @Test func onlyStruct() {
    assertExpansion(
      "@HCLDecodable class Thing {}", "class Thing {}",
      diagnostics: [
        DiagnosticSpec(message: "@HCLDecodable applies only to a struct", line: 1, column: 1)
      ])
  }

  @Test func propertyWithoutFieldMacroOrValue() {
    assertExpansion(
      """
      @HCLDecodable
      struct Thing {
        @HCLAttribute let name: String
        let other: Int
      }
      """,
      """
      struct Thing {
        let name: String
        let other: Int
      }
      """,
      diagnostics: [
        DiagnosticSpec(
          message:
            "@HCLDecodable sets only properties with a field macro; give this property a value",
          line: 4, column: 3)
      ])
  }

  @Test func letPropertyWithValue() {
    assertExpansion(
      """
      @HCLDecodable
      struct Thing {
        @HCLAttribute let name = ""
      }
      """,
      """
      struct Thing {
        let name = ""
      }
      """,
      diagnostics: [
        DiagnosticSpec(
          message: "@HCLAttribute cannot decode a 'let' property that has a value",
          line: 3, column: 26, fixIts: [FixItSpec(message: "Change 'let' to 'var'")])
      ])
  }

  @Test func twoFieldMacros() {
    assertExpansion(
      """
      @HCLDecodable
      struct Thing {
        @HCLAttribute @HCLLabel var name = ""
      }
      """,
      """
      struct Thing {
        var name = ""
      }
      """,
      diagnostics: [
        DiagnosticSpec(message: "A property can have only one field macro", line: 3, column: 17)
      ])
  }

  @Test func computedProperty() {
    assertExpansion(
      """
      @HCLDecodable
      struct Thing {
        @HCLAttribute var name: String { "" }
      }
      """,
      """
      struct Thing {
        var name: String { "" }
      }
      """,
      diagnostics: [
        DiagnosticSpec(
          message: "@HCLAttribute applies only to a property that can be set", line: 3, column: 3)
      ])
  }

  @Test func notProperty() {
    assertExpansion(
      """
      struct Thing {
        @HCLBlock func name() {}
      }
      """,
      """
      struct Thing {
        func name() {}
      }
      """,
      diagnostics: [
        DiagnosticSpec(message: "@HCLBlock applies only to a property", line: 2, column: 3)
      ])
  }
}
