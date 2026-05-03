import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import XCTest

// Macro implementations build for the host, so the corresponding module is not available when cross-compiling. Cross-compiled tests may still make use of the macro itself in end-to-end tests.
#if canImport(InitializationMacros)
import InitializationMacros

let testMacros: [String: Macro.Type] = [
    "Initializable": InitializableMacro.self,
    "InitializationIgnored": InitializationIgnoredMacro.self,
    "ArgumentLabel": ArgumentLabelMacro.self,
    "ArgumentDefault": ArgumentDefaultMacro.self,
]
#endif

final class InitializationTests: XCTestCase {
    func test_givenStructWithStoredProperties_whenInitializableExpands_thenGeneratesMemberwiseInit() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @Initializable
            struct User {
                let id: Int
                var name: String
            }
            """,
            expandedSource: """
            struct User {
                let id: Int
                var name: String

                internal init(
                    id: Int,
                    name: String
                ) {
                    self.id = id
                    self.name = name
                }
            }
            """,
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenExplicitAccessOverride_whenInitializableExpands_thenInitializerUsesProvidedAccess() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @Initializable(.package)
            struct PublicType {
                let value: Int
            }
            """,
            expandedSource: """
            struct PublicType {
                let value: Int

                package init(
                    value: Int
                ) {
                    self.value = value
                }
            }
            """,
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenPropertyCustomizationMacros_whenInitializableExpands_thenAppliesLabelDefaultAndIgnoreRules() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @Initializable
            struct Config {
                @ArgumentLabel("baseURL")
                var url: String
                @ArgumentDefault(3)
                var retries: Int
                @InitializationIgnored
                var transient: String
            }
            """,
            expandedSource: """
            struct Config {
                var url: String
                var retries: Int
                var transient: String

                internal init(
                    baseURL url: String,
                    retries: Int = 3
                ) {
                    self.url = url
                    self.retries = retries
                }
            }
            """,
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenInitializedLetAndVar_whenInitializableExpands_thenInitializedLetIsSkippedAndVarGetsDefaultArgument() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @Initializable
            struct State {
                let id: Int = 1
                var count: Int = 0
                var name: String
            }
            """,
            expandedSource: """
            struct State {
                let id: Int = 1
                var count: Int = 0
                var name: String

                internal init(
                    count: Int = 0,
                    name: String
                ) {
                    self.count = count
                    self.name = name
                }
            }
            """,
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenClassAndActorTypes_whenInitializableExpands_thenGeneratesMemberwiseInitializers() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @Initializable
            class Service {
                var endpoint: String
            }

            @Initializable
            actor Counter {
                var value: Int
            }
            """,
            expandedSource: """
            class Service {
                var endpoint: String

                internal init(
                    endpoint: String
                ) {
                    self.endpoint = endpoint
                }
            }
            actor Counter {
                var value: Int

                internal init(
                    value: Int
                ) {
                    self.value = value
                }
            }
            """,
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenPropertyWrapperBackedProperty_whenInitializableExpands_thenWrappedPropertyIsIncluded() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @propertyWrapper
            struct Box<Value> {
                var wrappedValue: Value
            }

            @Initializable
            struct Wrapped {
                @Box var value: Int
            }
            """,
            expandedSource: """
            @propertyWrapper
            struct Box<Value> {
                var wrappedValue: Value
            }
            struct Wrapped {
                @Box var value: Int

                internal init(
                    value: Int
                ) {
                    self.value = value
                }
            }
            """,
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenIgnoredPropertyWithOtherCustomizationMacros_whenInitializableExpands_thenEmitsConflictDiagnostic() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @Initializable
            struct User {
                @InitializationIgnored
                @ArgumentLabel("userID")
                var id: Int
            }
            """,
            expandedSource: """
            struct User {
                var id: Int

                internal init() {
                }
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "@InitializationIgnored cannot be combined with @ArgumentLabel or @ArgumentDefault on the same property.",
                    line: 3,
                    column: 5
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenDuplicatePropertyCustomizationMacros_whenInitializableExpands_thenEmitsDuplicateAttributeDiagnosticAndSkipsProperty() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @Initializable
            struct User {
                @ArgumentLabel("id")
                @ArgumentLabel("identifier")
                var id: Int
                var name: String
            }
            """,
            expandedSource: """
            struct User {
                var id: Int
                var name: String

                internal init(
                    name: String
                ) {
                    self.name = name
                }
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "Duplicate @ArgumentLabel attributes are not allowed on the same property.",
                    line: 3,
                    column: 5
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenUnsupportedPropertyShapes_whenInitializableExpands_thenEmitsDiagnosticsAndSkipsUnsupportedProperties() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @Initializable
            struct Person {
                var firstName: String
                var fullName: String { firstName }
                var age = 0
            }
            """,
            expandedSource: """
            struct Person {
                var firstName: String
                var fullName: String { firstName }
                var age = 0

                internal init(
                    firstName: String
                ) {
                    self.firstName = firstName
                }
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "Property 'age' must have an explicit type annotation for @Initializable to synthesize a parameter.",
                    line: 5,
                    column: 9
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenObservedStoredPropertiesAndComputedProperty_whenInitializableExpands_thenIncludesObserversAndSkipsComputed() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @Initializable
            struct Settings {
                var threshold: Int {
                    willSet {}
                    didSet {}
                }
                var retries: Int = 0 {
                    didSet {}
                }
                var summary: String { "\\(threshold)-\\(retries)" }
            }
            """,
            expandedSource: """
            struct Settings {
                var threshold: Int {
                    willSet {}
                    didSet {}
                }
                var retries: Int = 0 {
                    didSet {}
                }
                var summary: String { "\\(threshold)-\\(retries)" }

                internal init(
                    threshold: Int,
                    retries: Int = 0
                ) {
                    self.threshold = threshold
                    self.retries = retries
                }
            }
            """,
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenDuplicateArgumentDefaultAttributes_whenInitializableExpands_thenEmitsDiagnosticAndSkipsProperty() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @Initializable
            struct User {
                @ArgumentDefault(1)
                @ArgumentDefault(2)
                var retries: Int
                var name: String
            }
            """,
            expandedSource: """
            struct User {
                var retries: Int
                var name: String

                internal init(
                    name: String
                ) {
                    self.name = name
                }
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "Duplicate @ArgumentDefault attributes are not allowed on the same property.",
                    line: 3,
                    column: 5
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenUnderscoreArgumentLabel_whenInitializableExpands_thenUsesWildcardExternalLabel() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @Initializable
            struct User {
                @ArgumentLabel("_")
                var id: Int
            }
            """,
            expandedSource: """
            struct User {
                var id: Int

                internal init(
                    _ id: Int
                ) {
                    self.id = id
                }
            }
            """,
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenNoEligibleProperties_whenInitializableExpands_thenGeneratesEmptyInitializer() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @Initializable
            struct EmptyInit {
                @InitializationIgnored
                var cache: String
                let id: Int = 1
            }
            """,
            expandedSource: """
            struct EmptyInit {
                var cache: String
                let id: Int = 1

                internal init() {
                }
            }
            """,
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenUnsupportedPropertyPattern_whenInitializableExpands_thenEmitsDiagnosticAndSkipsPattern() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @Initializable
            struct Person {
                var name: String
                var (x, y): (Int, Int)
            }
            """,
            expandedSource: """
            struct Person {
                var name: String
                var (x, y): (Int, Int)

                internal init(
                    name: String
                ) {
                    self.name = name
                }
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "Cannot synthesize initializer parameter for this property pattern; only simple identifier properties are supported.",
                    line: 4,
                    column: 9
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenUnsupportedDeclarationKind_whenInitializableExpands_thenEmitsDiagnosticAndAddsNoInitializer() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @Initializable
            enum Status {
                case ready
            }
            """,
            expandedSource: """
            enum Status {
                case ready
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "@Initializable can only be attached to a struct, class, or actor.",
                    line: 1,
                    column: 1
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenInitializationIgnoredAttachedToNonPropertyDeclaration_whenMacroExpands_thenEmitsStoredInstancePropertyDiagnostic() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            struct User {
                @InitializationIgnored
                func refresh() {}
            }
            """,
            expandedSource: """
            struct User {
                func refresh() {}
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "InitializationIgnored can only be applied to stored instance properties.",
                    line: 2,
                    column: 5
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenInitializationIgnoredAttachedToTypeMember_whenMacroExpands_thenEmitsTypeMemberDiagnostic() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            struct User {
                @InitializationIgnored
                static var cache: String = ""
            }
            """,
            expandedSource: """
            struct User {
                static var cache: String = ""
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "InitializationIgnored has no effect as the enclosing type is not marked with @Initializable.",
                    line: 2,
                    column: 5,
                    severity: .warning
                ),
                DiagnosticSpec(
                    message: "InitializationIgnored cannot be applied to type members.",
                    line: 2,
                    column: 5
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenArgumentLabelAttachedToNonPropertyDeclaration_whenMacroExpands_thenEmitsStoredInstancePropertyDiagnostic() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            struct User {
                @ArgumentLabel("id")
                func refresh() {}
            }
            """,
            expandedSource: """
            struct User {
                func refresh() {}
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "ArgumentLabel can only be applied to stored instance properties.",
                    line: 2,
                    column: 5
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenArgumentDefaultAttachedToTypeMember_whenMacroExpands_thenEmitsTypeMemberDiagnostic() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            struct User {
                @ArgumentDefault(1)
                static var retries: Int = 0
            }
            """,
            expandedSource: """
            struct User {
                static var retries: Int = 0
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "ArgumentDefault has no effect as the enclosing type is not marked with @Initializable.",
                    line: 2,
                    column: 5,
                    severity: .warning
                ),
                DiagnosticSpec(
                    message: "ArgumentDefault cannot be applied to type members.",
                    line: 2,
                    column: 5
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenArgumentLabelAndArgumentDefaultOnInstancePropertyInNonInitializableType_whenMacrosExpand_thenEmitMissingInitializableWarnings() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            struct User {
                @ArgumentLabel("id")
                @ArgumentDefault(1)
                var identifier: Int
            }
            """,
            expandedSource: """
            struct User {
                var identifier: Int
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "ArgumentLabel has no effect as the enclosing type is not marked with @Initializable.",
                    line: 2,
                    column: 5,
                    severity: .warning
                ),
                DiagnosticSpec(
                    message: "ArgumentDefault has no effect as the enclosing type is not marked with @Initializable.",
                    line: 2,
                    column: 5,
                    severity: .warning
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenInitializationIgnoredOnInstancePropertyInNonInitializableType_whenMacroExpands_thenEmitsMissingInitializableWarning() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            struct User {
                @InitializationIgnored
                var cache: String
            }
            """,
            expandedSource: """
            struct User {
                var cache: String
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "InitializationIgnored has no effect as the enclosing type is not marked with @Initializable.",
                    line: 2,
                    column: 5,
                    severity: .warning
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenArgumentLabelOnInstancePropertyInNonInitializableType_whenMacroExpands_thenEmitsMissingInitializableWarning() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            struct User {
                @ArgumentLabel("id")
                var identifier: Int
            }
            """,
            expandedSource: """
            struct User {
                var identifier: Int
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "ArgumentLabel has no effect as the enclosing type is not marked with @Initializable.",
                    line: 2,
                    column: 5,
                    severity: .warning
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenArgumentDefaultAttachedToNonPropertyDeclaration_whenMacroExpands_thenEmitsStoredInstancePropertyDiagnostic() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            struct User {
                @ArgumentDefault(1)
                func refresh() {}
            }
            """,
            expandedSource: """
            struct User {
                func refresh() {}
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "ArgumentDefault can only be applied to stored instance properties.",
                    line: 2,
                    column: 5,
                    severity: .error
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenArgumentLabelAttachedToTypeMemberInNonInitializableType_whenMacroExpands_thenEmitsWarningAndTypeMemberError() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            struct User {
                @ArgumentLabel("id")
                static var identifier: Int = 0
            }
            """,
            expandedSource: """
            struct User {
                static var identifier: Int = 0
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "ArgumentLabel has no effect as the enclosing type is not marked with @Initializable.",
                    line: 2,
                    column: 5,
                    severity: .warning
                ),
                DiagnosticSpec(
                    message: "ArgumentLabel cannot be applied to type members.",
                    line: 2,
                    column: 5,
                    severity: .error
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenArgumentDefaultAttachedToStaticMemberInInitializableType_whenMacroExpands_thenEmitsOnlyTypeMemberError() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @Initializable
            struct User {
                @ArgumentDefault(1)
                static var retries: Int = 0
            }
            """,
            expandedSource: """
            struct User {
                static var retries: Int = 0

                internal init() {
                }
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "ArgumentDefault cannot be applied to type members.",
                    line: 3,
                    column: 5,
                    severity: .error
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenIgnoredAndArgumentDefaultOnSameProperty_whenInitializableExpands_thenEmitsConflictDiagnostic() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            @Initializable
            struct User {
                @InitializationIgnored
                @ArgumentDefault(1)
                var id: Int
            }
            """,
            expandedSource: """
            struct User {
                var id: Int

                internal init() {
                }
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "@InitializationIgnored cannot be combined with @ArgumentLabel or @ArgumentDefault on the same property.",
                    line: 3,
                    column: 5,
                    severity: .error
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenArgumentLabelOnComputedPropertyInNonInitializableType_whenMacroExpands_thenEmitsWarningAndStoredInstancePropertyError() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            struct Status {
                @ArgumentLabel("raw")
                var code: Int { 0 }
            }
            """,
            expandedSource: """
            struct Status {
                var code: Int { 0 }
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "ArgumentLabel has no effect as the enclosing type is not marked with @Initializable.",
                    line: 2,
                    column: 5,
                    severity: .warning
                ),
                DiagnosticSpec(
                    message: "ArgumentLabel can only be applied to stored instance properties.",
                    line: 2,
                    column: 5,
                    severity: .error
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenInitializationIgnoredOnComputedPropertyInNonInitializableType_whenMacroExpands_thenEmitsWarningAndStoredInstancePropertyError() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            struct User {
                @InitializationIgnored
                var cache: String { "cached" }
            }
            """,
            expandedSource: """
            struct User {
                var cache: String { "cached" }
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "InitializationIgnored has no effect as the enclosing type is not marked with @Initializable.",
                    line: 2,
                    column: 5,
                    severity: .warning
                ),
                DiagnosticSpec(
                    message: "InitializationIgnored can only be applied to stored instance properties.",
                    line: 2,
                    column: 5,
                    severity: .error
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenArgumentDefaultOnComputedPropertyInNonInitializableType_whenMacroExpands_thenEmitsWarningAndStoredInstancePropertyError() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            struct User {
                @ArgumentDefault(1)
                var retries: Int { 0 }
            }
            """,
            expandedSource: """
            struct User {
                var retries: Int { 0 }
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "ArgumentDefault has no effect as the enclosing type is not marked with @Initializable.",
                    line: 2,
                    column: 5,
                    severity: .warning
                ),
                DiagnosticSpec(
                    message: "ArgumentDefault can only be applied to stored instance properties.",
                    line: 2,
                    column: 5,
                    severity: .error
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }

    func test_givenArgumentDefaultOnInstancePropertyInNonInitializableType_whenMacroExpands_thenEmitsMissingInitializableWarning() throws {
        #if canImport(InitializationMacros)
        assertMacroExpansion(
            """
            struct User {
                @ArgumentDefault(1)
                var retries: Int
            }
            """,
            expandedSource: """
            struct User {
                var retries: Int
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "ArgumentDefault has no effect as the enclosing type is not marked with @Initializable.",
                    line: 2,
                    column: 5,
                    severity: .warning
                )
            ],
            macros: testMacros
        )
        #else
        throw XCTSkip("macros are only supported when running tests for the host platform")
        #endif
    }
}
