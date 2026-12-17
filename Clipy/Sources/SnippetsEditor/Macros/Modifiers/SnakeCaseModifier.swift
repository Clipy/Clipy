import Foundation

extension SnippetMacro.ModifierDefinition {
    static let snakeCase = Self("snakecase", title: .SnippetsEditor.snakeCase) {
        words(in: $0).joined(separator: "_")
    }
}
