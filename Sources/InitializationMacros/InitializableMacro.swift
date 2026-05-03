import Foundation
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

public struct InitializableMacro: MemberMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo _: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard isSupportedDeclarationKind(declaration) else {
            context.diagnose(
                on: declaration,
                message: "@Initializable can only be attached to a struct, class, or actor."
            )
            return []
        }

        let accessLevel = resolveAccessLevel(
            from: node,
            declaration: declaration
        )
        let properties = collectEligibleMemberwiseProperties(from: declaration, context: context)
        let initializerDecl = initializerDeclaration(access: accessLevel, properties: properties)
        return [DeclSyntax(initializerDecl)]
    }
}

private enum AccessLevel: String {
    case `public`
    case `internal`
    case `fileprivate`
    case `private`
    case `package`
}

private struct PropertyInfo {
    let name: String
    let type: String
    let externalLabel: String
    let defaultValue: String?
}

private func isSupportedDeclarationKind(_ declaration: some DeclGroupSyntax) -> Bool {
    declaration.is(StructDeclSyntax.self)
        || declaration.is(ClassDeclSyntax.self)
        || declaration.is(ActorDeclSyntax.self)
}

private func modifierList(of declaration: some DeclGroupSyntax) -> DeclModifierListSyntax {
    if let structDecl = declaration.as(StructDeclSyntax.self) {
        return structDecl.modifiers
    }
    if let classDecl = declaration.as(ClassDeclSyntax.self) {
        return classDecl.modifiers
    }
    if let actorDecl = declaration.as(ActorDeclSyntax.self) {
        return actorDecl.modifiers
    }
    return DeclModifierListSyntax([])
}

private func resolveAccessLevel(
    from macroAttribute: AttributeSyntax,
    declaration: some DeclGroupSyntax
) -> AccessLevel {
    if let arguments = macroAttribute.arguments,
        case .argumentList(let argumentList) = arguments,
        let first = argumentList.first
    {
        let rawValue = first.expression.trimmedDescription
            .replacingOccurrences(of: ".", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let access = AccessLevel(rawValue: rawValue) {
            return access
        }
    }

    for modifier in modifierList(of: declaration) {
        switch modifier.name.text {
        case "public", "internal", "fileprivate", "private", "package":
            return AccessLevel(rawValue: modifier.name.text) ?? .internal
        case "open":
            return .public
        default:
            continue
        }
    }

    return .internal
}

private func parseStringLiteralArgument(from attribute: AttributeSyntax) -> String? {
    guard
        let arguments = attribute.arguments,
        case .argumentList(let argumentList) = arguments,
        let first = argumentList.first,
        let literal = first.expression.as(StringLiteralExprSyntax.self),
        let value = literal.representedLiteralValue
    else {
        return nil
    }
    return value
}

private func parseExpressionArgument(from attribute: AttributeSyntax) -> String? {
    guard
        let arguments = attribute.arguments,
        case .argumentList(let argumentList) = arguments,
        let first = argumentList.first
    else {
        return nil
    }
    return first.expression.trimmedDescription
}

private func collectEligibleMemberwiseProperties(
    from declaration: some DeclGroupSyntax,
    context: some MacroExpansionContext
) -> [PropertyInfo] {
    var properties: [PropertyInfo] = []

    for member in declaration.memberBlock.members {
        guard let variableDecl = member.decl.as(VariableDeclSyntax.self) else {
            continue
        }
        if variableDecl.isTypeMember {
            continue
        }

        let initializationIgnoredAttributes = variableDecl.attributes(
            named: "InitializationIgnored")
        let argumentLabelAttributes = variableDecl.attributes(named: "ArgumentLabel")
        let argumentDefaultAttributes = variableDecl.attributes(named: "ArgumentDefault")

        if !validatePropertyAttributes(
            argumentLabelAttributes: argumentLabelAttributes,
            argumentDefaultAttributes: argumentDefaultAttributes,
            initializationIgnoredAttributes: initializationIgnoredAttributes,
            context: context,
            variableDecl: variableDecl
        ) {
            continue
        }

        if !initializationIgnoredAttributes.isEmpty {
            continue
        }

        let customLabel = argumentLabelAttributes.first.flatMap(parseStringLiteralArgument)
        let customDefault = argumentDefaultAttributes.first.flatMap(parseExpressionArgument)

        for binding in variableDecl.bindings {

            if !isBindingValid(
                binding: binding,
                bindingSpecifier: variableDecl.bindingSpecifier,
                context: context
            ) {
                continue
            }

            if let propertyInfo = makePropertyInfo(
                binding: binding,
                customLabel: customLabel,
                customDefault: customDefault
            ) {
                properties.append(propertyInfo)
            }
        }
    }

    return properties
}

private func initializerDeclaration(
    access: AccessLevel,
    properties: [PropertyInfo]
) -> InitializerDeclSyntax {
    let parameterList = FunctionParameterListSyntax {
        for (index, property) in properties.enumerated() {
            FunctionParameterSyntax(
                firstName: parameterLabelToken(property.externalLabel),
                secondName: property.externalLabel == property.name
                    ? nil : .identifier(property.name),
                colon: .colonToken(trailingTrivia: .space),
                type: TypeSyntax(stringLiteral: property.type),
                defaultValue: property.defaultValue.map {
                    InitializerClauseSyntax(
                        equal: .equalToken(trailingTrivia: .space),
                        value: ExprSyntax(stringLiteral: $0)
                    )
                },
                trailingComma: index < properties.count - 1 ? .commaToken() : nil,
                trailingTrivia: .newline
            )
        }
    }

    let bodyStatements = CodeBlockItemListSyntax {
        for property in properties {
            CodeBlockItemSyntax(
                item: .expr(ExprSyntax(stringLiteral: "self.\(property.name) = \(property.name)")),
                trailingTrivia: .newline
            )
        }
    }

    let parameterClause: FunctionParameterClauseSyntax
    if properties.isEmpty {
        parameterClause = FunctionParameterClauseSyntax(
            leftParen: .leftParenToken(),
            parameters: parameterList,
            rightParen: .rightParenToken()
        )
    } else {
        parameterClause = FunctionParameterClauseSyntax(
            leftParen: .leftParenToken(trailingTrivia: .newline),
            parameters: parameterList,
            rightParen: .rightParenToken()
        )
    }

    return InitializerDeclSyntax(
        modifiers: [
            DeclModifierSyntax(
                name: accessModifierToken(access),
                trailingTrivia: .space
            )
        ],
        signature: FunctionSignatureSyntax(
            parameterClause: parameterClause
        ),
        body: CodeBlockSyntax(
            leftBrace: .leftBraceToken(leadingTrivia: .space, trailingTrivia: .newline),
            statements: bodyStatements,
            rightBrace: .rightBraceToken()
        )
    )
}

private func makePropertyInfo(
    binding: PatternBindingSyntax,
    customLabel: String?,
    customDefault: String?
) -> PropertyInfo? {
    guard let propertyName = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text
    else {
        return nil
    }
    guard let typeAnnotation = binding.typeAnnotation else {
        return nil
    }
    let inferredDefault = binding.initializer?.value.trimmedDescription
    let defaultValue = customDefault ?? inferredDefault
    let externalLabel = customLabel ?? propertyName
    return PropertyInfo(
        name: propertyName,
        type: typeAnnotation.type.trimmedDescription,
        externalLabel: externalLabel,
        defaultValue: defaultValue
    )
}

private func isBindingValid(
    binding: PatternBindingSyntax,
    bindingSpecifier: TokenSyntax,
    context: some MacroExpansionContext
) -> Bool {
    var isValid = true
    if binding.accessorBlock != nil {
        let maybeName = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text
        let displayName = maybeName.map { "'\($0)'" } ?? "this declaration"
        context.diagnose(
            on: binding.pattern,
            message:
                "Cannot synthesize initializer parameter for \(displayName) because accessor-backed properties are unsupported."
        )
        isValid = false
    }

    if binding.pattern.as(IdentifierPatternSyntax.self) == nil {
        context.diagnose(
            on: binding.pattern,
            message:
                "Cannot synthesize initializer parameter for this property pattern; only simple identifier properties are supported."
        )
        isValid = false
    }

    let propertyName =
        binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text
        ?? binding.trimmedDescription
    if binding.typeAnnotation == nil {
        context.diagnose(
            on: binding.pattern,
            message:
                "Property '\(propertyName)' must have an explicit type annotation for @Initializable to synthesize a parameter."
        )
        isValid = false
    }

    let isLet = bindingSpecifier.tokenKind == .keyword(.let)
    if isLet && binding.initializer != nil {
        isValid = false
    }

    return isValid
}

private func validatePropertyAttributes(
    argumentLabelAttributes: [AttributeSyntax],
    argumentDefaultAttributes: [AttributeSyntax],
    initializationIgnoredAttributes: [AttributeSyntax],
    context: some MacroExpansionContext,
    variableDecl: VariableDeclSyntax
) -> Bool {
    var isValid = true
    if diagnoseDuplicateAttributes(
        argumentLabelAttributes,
        argumentDefaultAttributes,
        context: context,
        variableDecl: variableDecl
    ) {
        isValid = false
    }

    if !initializationIgnoredAttributes.isEmpty
        && (!argumentLabelAttributes.isEmpty || !argumentDefaultAttributes.isEmpty)
    {
        context.diagnose(
            on: variableDecl,
            message:
                "@InitializationIgnored cannot be combined with @ArgumentLabel or @ArgumentDefault on the same property."
        )
        isValid = false
    }
    return isValid
}
private func diagnoseDuplicateAttributes(
    _ argumentLabelAttributes: [AttributeSyntax],
    _ argumentDefaultAttributes: [AttributeSyntax],
    context: some MacroExpansionContext,
    variableDecl: VariableDeclSyntax
) -> Bool {
    var hasDuplicateAttribute = false
    if argumentLabelAttributes.count > 1 {
        context.diagnose(
            on: variableDecl,
            message: "Duplicate @ArgumentLabel attributes are not allowed on the same property."
        )
        hasDuplicateAttribute = true
    }
    if argumentDefaultAttributes.count > 1 {
        context.diagnose(
            on: variableDecl,
            message: "Duplicate @ArgumentDefault attributes are not allowed on the same property."
        )
        hasDuplicateAttribute = true
    }
    return hasDuplicateAttribute
}

extension VariableDeclSyntax {
    fileprivate func attributes(named name: String) -> [AttributeSyntax] {
        return attributes.compactMap { element in
            guard let attribute = element.as(AttributeSyntax.self) else {
                return nil
            }
            return attribute.lastName == name ? attribute : nil
        }
    }
}

private func parameterLabelToken(_ label: String) -> TokenSyntax {
    label == "_" ? .wildcardToken() : .identifier(label)
}

private func accessModifierToken(_ access: AccessLevel) -> TokenSyntax {
    switch access {
    case .public:
        return .keyword(.public)
    case .internal:
        return .keyword(.internal)
    case .fileprivate:
        return .keyword(.fileprivate)
    case .private:
        return .keyword(.private)
    case .package:
        return .keyword(.package)
    }
}
