import SwiftCompilerPlugin
import SwiftSyntaxMacros

@main
struct InitializationPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [
        InitializableMacro.self,
        InitializationIgnoredMacro.self,
        ArgumentLabelMacro.self,
        ArgumentDefaultMacro.self,
    ]
}
