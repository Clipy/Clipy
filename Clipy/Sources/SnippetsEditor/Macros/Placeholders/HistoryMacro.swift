//
//  HistoryMacro.swift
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
    static let history = Self(
        "history",
        examples: [
            .init(.SnippetsEditor.historyPosition, .number(initial: 1, range: 1...1000) { "history:\($0)" }),
            .init(.SnippetsEditor.historyRange, .number(initial: 5, range: 2...1000) { "history:1..\($0)" })
        ],
        titleForArguments: { arguments in
            arguments.contains("..") ? .SnippetsEditor.historyRange : .SnippetsEditor.historyPosition
        },
        parse: { suffix in
            guard let match = suffix.wholeMatch(of: #/:([1-9][0-9]*)(?:\.\.([1-9][0-9]*))?/#),
                  let first = Int(match.1), let last = Int(match.2 ?? match.1), first <= last else { return nil }
            // Convert one-based menu positions to zero-based indices once, at parse time.
            return .source(.history((first - 1)..<last))
        }
    )
}
