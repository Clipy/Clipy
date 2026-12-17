import Foundation

extension SnippetMacro.PlaceholderDefinition {
    static let weekday = formattedDate("weekday", examples: [.init(.SnippetsEditor.weekday, "weekday")]) { formatter in
        formatter.dateFormat = "EEEE"
    }
}
