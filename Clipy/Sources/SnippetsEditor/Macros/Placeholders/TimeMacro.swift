import Foundation

extension SnippetMacro.PlaceholderDefinition {
    static let time = formattedDate("time", examples: [.init(.SnippetsEditor.currentTime, "time")]) { formatter in
        formatter.timeStyle = .short
    }
}
