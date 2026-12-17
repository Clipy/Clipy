import Foundation

extension SnippetMacro.ModifierDefinition {
    static let json = Self("json", title: .SnippetsEditor.jsonString) { value in
        // JSON adds two quotes and escaping can only increase the UTF-8 size.
        guard value.utf8.count <= SnippetMacro.maximumExpansionBytes - 2 else {
            throw SnippetMacro.ExpansionError.sizeLimitExceeded
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let data = try encoder.encode(value)
        guard data.count <= SnippetMacro.maximumExpansionBytes else { throw SnippetMacro.ExpansionError.sizeLimitExceeded }
        return String(data: data, encoding: .utf8)
    }
}
