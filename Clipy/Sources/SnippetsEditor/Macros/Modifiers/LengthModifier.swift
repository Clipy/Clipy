import Foundation

extension SnippetMacro.ModifierDefinition {
    static let length = Self("length", title: .SnippetsEditor.characterCount) {
        String($0.count)
    }
}
