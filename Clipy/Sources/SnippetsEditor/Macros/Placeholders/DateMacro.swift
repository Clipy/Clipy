//
//  DateMacro.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/17.
//
//  Copyright © 2015-2026 Clipy Project.
//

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
