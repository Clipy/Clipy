//
//  SnippetMacroExpansion.swift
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

extension SnippetMacro {
    /// Combined bytes of clipboard and history text before applying modifiers.
    static let maximumInputBytes = 10 * 1024 * 1024
    /// UTF-8 bytes per modifier result and per expanded snippet.
    static let maximumExpansionBytes = 1024 * 1024

    struct Expansion {
        var text = ""
        var isConcealed = false
        // Accessibility uses UTF-16 offsets, including in front of emoji and combining marks.
        var cursor: Int?
    }

    enum ExpansionError: Error {
        case unavailableText
        case failedModifier
        case duplicateCursor
        case sizeLimitExceeded
    }

    private enum Part {
        case literal(Substring)
        case expression(Expression, original: Substring)
    }

    struct Template {
        private var parts: [Part] = []
        private var hasMacros = false
        private var historyIndices = IndexSet()
        var historyLimit: Int { historyIndices.last.map { $0 + 1 } ?? 0 }

        var macroRanges: [NSRange] {
            parts.compactMap { part in
                guard case let .expression(_, original) = part else { return nil }
                return NSRange(original.startIndex..<original.endIndex, in: original.base)
            }
        }

        init(_ template: String) {
            guard template.contains("{{") else {
                parts = [.literal(template[...])]
                return
            }
            let token = #/(\\)?\{\{([^{}\r\n]+)\}\}/#.matchingSemantics(.unicodeScalar)
            var start = template.startIndex
            for match in template.matches(of: token) {
                parts.append(.literal(template[start..<match.range.lowerBound]))
                start = match.range.upperBound
                if match.1 != nil {
                    parts.append(.literal(match.0.dropFirst()))
                } else if let expression = Expression(match.2) {
                    hasMacros = true
                    parts.append(.expression(expression, original: match.0))
                    if case .source(.history(let indices)) = expression.placeholder {
                        historyIndices.insert(integersIn: indices)
                    }
                } else {
                    parts.append(.literal(match.0))
                }
            }
            parts.append(.literal(template[start...]))
        }

        func expand(
            now: Date = .now,
            timeZone: TimeZone = .current,
            locale: Locale = .current,
            history: (IndexSet) -> [String]? = { _ in nil },
            clipboard: () -> String? = { nil }
        ) throws(ExpansionError) -> Expansion {
            let context = Context(now: now, timeZone: timeZone, locale: locale)
            lazy var clipboardText = clipboard()
            lazy var historyTexts = history(historyIndices)
            var output = Expansion()

            func append(_ fragment: some StringProtocol) throws(ExpansionError) {
                if hasMacros, fragment.utf8.count > maximumExpansionBytes - output.text.utf8.count {
                    throw .sizeLimitExceeded
                }
                output.text.append(contentsOf: fragment)
            }

            for part in parts {
                switch part {
                case .literal(let literal):
                    try append(literal)
                case let .expression(expression, original):
                    switch expression.placeholder {
                    case .cursor:
                        guard output.cursor == nil else { throw .duplicateCursor }
                        output.cursor = output.text.utf16.count
                    case .source(.clipboard):
                        guard let clipboardText else { throw .unavailableText }
                        try append(expression.applyModifiers(to: clipboardText))
                    case .source(.history(let indices)):
                        guard let historyTexts, historyTexts.count == historyIndices.count else {
                            throw .unavailableText
                        }
                        // The batch omits unreferenced items. Each requested range is contiguous in it.
                        let start = historyIndices.count(in: 0..<indices.lowerBound)
                        let values = historyTexts[start..<(start + indices.count)]
                        let value = values.joined(separator: "\n")
                        try append(expression.applyModifiers(to: value))
                    case .text(let evaluate):
                        if let value = evaluate(context) {
                            try append(expression.applyModifiers(to: value))
                        } else {
                            try append(original)
                        }
                    }
                }
            }
            return output
        }
    }
}
