//
//  ReplaceModifier.swift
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

extension SnippetMacro.ModifierDefinition {
    static let replace = Self("replace", example: .init(.SnippetsEditor.replaceText, "replace:foo:bar")) { suffix in
        guard suffix.first == ":" else { return nil }
        let fields = suffix.dropFirst().split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        guard fields.count == 2, !fields[0].isEmpty else { return nil }
        let from = String(fields[0])
        let replacement = String(fields[1])
        let replacementBytes = replacement.utf8.count
        return { input in
            // Each match consumes at least one byte. Only scan when the worst case could exceed the limit.
            if input.utf8.count > SnippetMacro.maximumExpansionBytes / max(1, replacementBytes) {
                try checkReplacementSize(in: input, replacing: from, replacementBytes: replacementBytes)
            }
            return input.replacingOccurrences(of: from, with: replacement)
        }
    }

    private static func checkReplacementSize(
        in input: String, replacing target: String, replacementBytes: Int
    ) throws(SnippetMacro.ExpansionError) {
        // Canonically equivalent matches can have different UTF-8 lengths. Count the unchanged spans.
        var remaining = SnippetMacro.maximumExpansionBytes
        var start = input.startIndex
        while let match = input.range(of: target, range: start..<input.endIndex) {
            remaining -= input[start..<match.lowerBound].utf8.count
            guard replacementBytes <= remaining else { throw .sizeLimitExceeded }
            remaining -= replacementBytes
            start = match.upperBound
        }
        guard input[start...].utf8.count <= remaining else { throw .sizeLimitExceeded }
    }
}
