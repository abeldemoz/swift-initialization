import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

extension MacroExpansionContext {
    func diagnose(
        on node: some SyntaxProtocol,
        message: String,
        severity: DiagnosticSeverity = .error
    ) {
        diagnose(
            Diagnostic(
                node: Syntax(node),
                message: MacroDiagnosticMessage(
                    message: message,
                    severity: severity
                )
            )
        )
    }

    var nearestEnclosingNominalType: Syntax? {
        return lexicalContext.first(where: { declaration in
            declaration.as(StructDeclSyntax.self) != nil
                || declaration.as(ClassDeclSyntax.self) != nil
                || declaration.as(EnumDeclSyntax.self) != nil
                || declaration.as(ActorDeclSyntax.self) != nil
        })
    }
}

func emitDiagnosticIfEnclosingTypeIsNotInitializable(
    _ variableDecl: VariableDeclSyntax,
    context: some MacroExpansionContext,
    attributeName: String
) {
    guard let nearestEnclosingNominalType = context.nearestEnclosingNominalType else {
        emitDiagnosticIfNotInstancePropertyDeclaration(
            variableDecl,
            context: context,
            attributeName: attributeName
        )
        return
    }

    let initializableAttributeName = "Initializable"
    var hasAttribute = false
    if let structDecl = nearestEnclosingNominalType.as(StructDeclSyntax.self),
        structDecl.attributes.hasAttribute(named: initializableAttributeName)
    {
        hasAttribute = true
    }
    if let classDecl = nearestEnclosingNominalType.as(ClassDeclSyntax.self),
        classDecl.attributes.hasAttribute(named: initializableAttributeName)
    {
        hasAttribute = true
    }
    if let actorDecl = nearestEnclosingNominalType.as(ActorDeclSyntax.self),
        actorDecl.attributes.hasAttribute(named: initializableAttributeName)
    {
        hasAttribute = true
    }

    if !hasAttribute {
        context.diagnose(
            on: variableDecl,
            message: "\(attributeName) has no effect as the enclosing type is not marked with @\(initializableAttributeName).",
            severity: .warning
        )
    }
}

func emitDiagnosticIfNotInstancePropertyDeclaration(
    _ declaration: DeclSyntaxProtocol,
    context: some MacroExpansionContext,
    attributeName: String
) {
    context.diagnose(
        on: declaration,
        message: "\(attributeName) can only be applied to stored instance properties."
    )
}

func emitDiagnosticIfAttachedToTypeMember(
    _ variableDecl: VariableDeclSyntax,
    context: some MacroExpansionContext,
    attributeName: String
) {
    if variableDecl.isTypeMember {
        context.diagnose(
            on: variableDecl,
            message: "\(attributeName) cannot be applied to type members."
        )
    }
}

extension VariableDeclSyntax {
    var isTypeMember: Bool {
        modifiers.contains(where: {
            $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.class)
        })
    }
}

extension PatternBindingSyntax {
    var isComputedProperty: Bool {
        guard let accessorBlock else {
            return false
        }

        switch accessorBlock.accessors {
        case .accessors(let accessors):
            return accessors.contains { accessor in
                switch accessor.accessorSpecifier.tokenKind {
                case .keyword(.get), .keyword(.set):
                    return true
                default:
                    return false
                }
            }
        case .getter:
            return true
        }
    }

    var hasPropertyObservers: Bool {
        guard let accessorBlock else {
            return false
        }

        switch accessorBlock.accessors {
        case .accessors(let accessors):
            return accessors.contains { accessor in
                switch accessor.accessorSpecifier.tokenKind {
                case .keyword(.willSet), .keyword(.didSet):
                    return true
                default:
                    return false
                }
            }
        case .getter:
            return false
        }
    }
}

extension AttributeListSyntax {
    fileprivate func hasAttribute(named name: String) -> Bool {
        return contains(where: { element in
            guard let attribute = element.as(AttributeSyntax.self) else {
                return false
            }
            return attribute.lastName == name
        })
    }
}

extension AttributeSyntax {
    var lastName: String {
        let rawName = attributeName.trimmedDescription
        if let last = rawName.split(separator: ".").last {
            return String(last)
        }
        return rawName
    }
}

private struct MacroDiagnosticMessage: DiagnosticMessage {
    let message: String
    let severity: DiagnosticSeverity

    var diagnosticID: MessageID {
        MessageID(domain: "InitializationMacros", id: "initialization")
    }
}
