import Foundation

extension SnippetMacro.PlaceholderDefinition {
    static let date = formattedDate("date", examples: [
        .init(.SnippetsEditor.today, "date"),
        .init(.SnippetsEditor.dayOffset, .number(initial: 1, range: -9999...9999) { days in
            "date\(days >= 0 ? "+" : "")\(days)d"
        }),
        .init(.SnippetsEditor.nextWeek, "date+1w"),
        .init(.SnippetsEditor.customDate, "date:yyyy-MM-dd"),
        .init(.SnippetsEditor.endOfMonth, "date:endOfMonth")
    ]) { formatter in
        formatter.dateStyle = .medium
    }
}
