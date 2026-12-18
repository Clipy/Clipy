//
//  SnippetMacroCompletion.swift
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

/// For {{history:1|tr▏im|uppercase}}, complete "tr" and preserve the surrounding expression.
struct SnippetMacroCompletion: Equatable {
    let replacementRange: NSRange
    let queryRange: NSRange
    private let prefix: String
    private let query: String
    private let arguments: String
    private let suffix: String
    private let kind: SnippetMacroCatalog.Kind

    init?(in string: String, at caret: Int) {
        let text = string as NSString
        guard caret >= 2, caret <= text.length else { return nil }

        // Limit the lookback on every keystroke, even in large single-line snippets.
        let start = max(0, caret - 256)
        let left = text.range(
            of: #"(?<!\\)\{\{[^{}\r\n]*\z"#, options: .regularExpression,
            range: NSRange(location: start, length: caret - start)
        )
        guard left.location != NSNotFound else { return nil }

        let body = text.substring(with: left).dropFirst(2)
        let boundary = body.lastIndex(of: "|").map(body.index(after:)) ?? body.startIndex
        prefix = String(body[..<boundary])
        query = String(body[boundary...])
        kind = prefix.isEmpty ? .placeholder : .modifier
        queryRange = NSRange(location: caret - query.utf16.count, length: query.utf16.count)

        // Only consume text to the right of the caret inside a closed macro on this line.
        let right = text.range(
            of: #"^[^{}\r\n]*\}\}"#, options: .regularExpression,
            range: NSRange(location: caret, length: text.length - caret)
        )
        let isClosed = right.location != NSNotFound
        replacementRange = isClosed ? NSUnionRange(left, right) : left
        guard !isClosed || kind.name(in: query[...]) == query else { return nil }

        let tail = isClosed ? text.substring(with: right).dropLast(2) : ""
        let remainder = tail.prefix { $0 != "|" }
        let name = kind.name(in: remainder)
        arguments = String(remainder[name.endIndex...])
        suffix = String(tail[remainder.endIndex...])
    }

    var suggestions: [SnippetMacroCatalog.Example] {
        let examples: [SnippetMacroCatalog.Example]
        switch kind {
        case .placeholder:
            examples = SnippetMacroCatalog.placeholderExamples(matching: query)
        case .modifier:
            guard let expression = SnippetMacro.Expression(prefix.dropLast()), expression.placeholder.supportsModifiers else { return [] }
            let search = query.trimmingCharacters(in: .whitespaces).lowercased()
            examples = SnippetMacroCatalog.modifierExamples.filter { $0.code.hasPrefix(search) }
        }

        guard !arguments.isEmpty || !suffix.isEmpty else { return examples }
        let restored = arguments.isEmpty ? examples : restoringArguments(in: examples)
        return restored.filter { SnippetMacro.Expression((prefix + $0.code + suffix)[...]) != nil }
    }

    private func restoringArguments(in examples: [SnippetMacroCatalog.Example]) -> [SnippetMacroCatalog.Example] {
        var seen = Set<String>()
        return examples.compactMap { example in
            let name = String(kind.name(in: example.code[...]))
            guard seen.insert(name).inserted else { return nil }
            switch kind {
            case .placeholder:
                return SnippetMacroCatalog.placeholderExample(named: name, arguments: arguments)
            case .modifier:
                return .init(example.title, name + arguments, hint: example.hint)
            }
        }
    }

    func replacement(for example: SnippetMacroCatalog.Example) -> String {
        "{{" + prefix + example.code + suffix + "}}"
    }
}
