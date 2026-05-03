import SwiftSyntax
import SwiftSyntaxMacros

public struct InitializationIgnoredMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let variableDecl = declaration.as(VariableDeclSyntax.self) else {
            emitDiagnosticIfNotInstancePropertyDeclaration(
                declaration,
                context: context,
                attributeName: node.attributeName.trimmedDescription
            )
            return []
        }

        emitDiagnosticIfEnclosingTypeIsNotInitializable(
            variableDecl, 
            context: context, 
            attributeName: node.attributeName.trimmedDescription
        )

        emitDiagnosticIfAttachedToTypeMember(
            variableDecl,
            context: context,
            attributeName: node.attributeName.trimmedDescription
        )

        if variableDecl.bindings.contains(where: \.isComputedProperty) {
            emitDiagnosticIfNotInstancePropertyDeclaration(
                variableDecl,
                context: context,
                attributeName: node.attributeName.trimmedDescription
            )
        }

        return []
    }
}
