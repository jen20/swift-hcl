import SwiftCompilerPlugin
import SwiftSyntaxMacros

@main
struct HCLMacrosPlugin: CompilerPlugin {
  let providingMacros: [any Macro.Type] = [
    HCLDecodableMacro.self, HCLFieldMacro.self,
  ]
}
