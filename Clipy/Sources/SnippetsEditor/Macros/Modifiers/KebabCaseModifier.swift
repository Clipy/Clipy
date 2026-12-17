import Foundation

extension SnippetMacro.ModifierDefinition {
    static let kebabCase = Self("kebabcase", title: .SnippetsEditor.kebabCase) {
        words(in: $0).joined(separator: "-")
    }
}
