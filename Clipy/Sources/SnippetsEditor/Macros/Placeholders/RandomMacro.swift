//
//  RandomMacro.swift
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
    static let random = Self(
        "random",
        examples: [
            .init(.SnippetsEditor.randomNumber, "random:1..100"),
            .init(.SnippetsEditor.randomItem, "random:A,B,C")
        ],
        titleForArguments: { arguments in
            arguments.contains(",") ? .SnippetsEditor.randomItem : .SnippetsEditor.randomNumber
        },
        parse: { suffix in
            guard suffix.first == ":" else { return nil }
            let argument = suffix.dropFirst()
            if let range = argument.wholeMatch(of: #/(-?[0-9]+)\.\.(-?[0-9]+)/#),
               let first = Int(range.1), let last = Int(range.2), first <= last {
                return .text { _ in String(Int.random(in: first...last)) }
            }
            let choices = argument.split(separator: ",", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard choices.count >= 2, !choices.contains("") else { return nil }
            return .text { _ in choices.randomElement() }
        }
    )
}
