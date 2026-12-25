//
//  DateFormatting.swift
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
    static func formattedDate(
        _ name: String,
        examples: [SnippetMacroCatalog.Example],
        titleForArguments: ((String) -> LocalizedStringResource)? = nil,
        configure: @escaping (DateFormatter) -> Void
    ) -> Self {
        Self(name, examples: examples, titleForArguments: titleForArguments) { suffix in
            let pattern = #/(?:([+-][0-9]{1,4})([dmhwMy]))?(?::(.{1,128}))?/#
            guard let match = suffix.wholeMatch(of: pattern) else { return nil }
            return .text { context in
                formatDate(context, offset: match.1, unit: match.2, pattern: match.3, configure: configure)
            }
        }
    }

    private static func formatDate(
        _ context: SnippetMacro.Context, offset: Substring?, unit: Substring?, pattern: Substring?, configure: (DateFormatter) -> Void
    ) -> String? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = context.timeZone
        var date = context.now
        if let offset, let unit {
            let units: [Substring: Calendar.Component] = [
                "d": .day, "m": .minute, "h": .hour, "w": .weekOfYear, "M": .month, "y": .year
            ]
            guard let component = units[unit], let amount = Int(offset),
                  let adjusted = calendar.date(byAdding: component, value: amount, to: context.now) else { return nil }
            date = adjusted
        }

        var format = pattern
        if format == "endOfMonth" || format?.hasPrefix("endOfMonth:") == true {
            guard let interval = calendar.dateInterval(of: .month, for: date),
                  let last = calendar.date(byAdding: .day, value: -1, to: interval.end) else { return nil }
            date = last
            format = format?.dropFirst("endOfMonth:".count)
            if format?.isEmpty == true { format = nil }
        }

        let formatter = DateFormatter()
        formatter.locale = context.locale
        formatter.calendar = calendar
        formatter.timeZone = context.timeZone
        if let format {
            formatter.dateFormat = String(format)
        } else {
            configure(formatter)
        }
        let result = formatter.string(from: date)
        return result.isEmpty ? nil : result
    }
}
