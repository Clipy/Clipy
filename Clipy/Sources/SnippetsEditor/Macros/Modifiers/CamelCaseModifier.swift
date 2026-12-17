import Foundation

extension SnippetMacro.ModifierDefinition {
    static let camelCase = Self("camelcase", title: .SnippetsEditor.camelCase) { value in
        let words = words(in: value)
        return (words.first ?? "") + words.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
    }
}
