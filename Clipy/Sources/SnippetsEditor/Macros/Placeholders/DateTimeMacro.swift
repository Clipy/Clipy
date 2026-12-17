import Foundation

extension SnippetMacro.PlaceholderDefinition {
    static let dateTime = formattedDate("datetime", examples: [.init(.SnippetsEditor.dateAndTime, "datetime")]) { formatter in
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
    }
}
