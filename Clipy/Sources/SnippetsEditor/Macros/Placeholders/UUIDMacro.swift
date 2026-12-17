import Foundation

extension SnippetMacro.PlaceholderDefinition {
    static let uuid = Self("uuid", title: .SnippetsEditor.uniqueIdentifier, placeholder: .text { _ in UUID().uuidString })
}
