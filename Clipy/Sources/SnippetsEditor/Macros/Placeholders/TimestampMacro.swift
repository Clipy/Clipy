import Foundation

extension SnippetMacro.PlaceholderDefinition {
    static let timestamp = Self("timestamp", title: .SnippetsEditor.unixTimestamp, placeholder: .text { context in
        String(Int(context.now.timeIntervalSince1970.rounded(.down)))
    })
}
