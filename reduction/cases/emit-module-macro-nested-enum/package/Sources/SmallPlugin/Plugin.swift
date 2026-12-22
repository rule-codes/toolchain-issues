import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxMacros

/// Adds a nested `@dynamicMemberLookup` enum that carries the extension macro `@Conform`.
struct Nest: MemberMacro {
    static func expansion(
        of _: AttributeSyntax, providingMembersOf _: some DeclGroupSyntax,
        conformingTo _: [TypeSyntax], in _: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        [
            """
            @Conform @dynamicMemberLookup public enum Inner {
                case a(Int)
                public subscript<T>(dynamicMember k: KeyPath<Int, T>) -> T {
                    switch self { case .a(let v): v[keyPath: k] }
                }
            }
            """
        ]
    }
}

/// Returns `extension Outer.Inner: P {}`.
struct Conform: ExtensionMacro {
    static func expansion(
        of _: AttributeSyntax, attachedTo _: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo _: [TypeSyntax], in _: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        [try ExtensionDeclSyntax("extension \(type.trimmed): P {}")]
    }
}

@main struct Plugin: CompilerPlugin {
    let providingMacros: [any Macro.Type] = [Nest.self, Conform.self]
}
