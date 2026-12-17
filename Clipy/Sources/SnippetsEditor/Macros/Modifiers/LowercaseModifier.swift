import Foundation

extension SnippetMacro.ModifierDefinition {
    static let lowercase = Self("lowercase", title: .SnippetsEditor.lowercase) {
        $0.lowercased()
    }
}
