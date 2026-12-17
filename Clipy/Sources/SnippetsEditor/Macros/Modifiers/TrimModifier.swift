import Foundation

extension SnippetMacro.ModifierDefinition {
    static let trim = Self("trim", title: .SnippetsEditor.trim) {
        $0.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
