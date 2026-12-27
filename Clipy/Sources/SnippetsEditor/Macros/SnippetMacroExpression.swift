//
//  SnippetMacroExpression.swift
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
    /// The contents of one token, for example "history:2|trim|uppercase".
    struct Expression {
        let placeholder: Placeholder
        private let modifiers: [Modifier]

        init?(_ body: Substring) {
            let parts = body.split(separator: "|", omittingEmptySubsequences: false)
            guard let first = parts.first?.trimmingCharacters(in: .whitespaces),
                  let placeholder = SnippetMacroCatalog.parsePlaceholder(first),
                  parts.count == 1 || placeholder.supportsModifiers else { return nil }

            var modifiers: [Modifier] = []
            for part in parts.dropFirst() {
                guard let modifier = SnippetMacroCatalog.parseModifier(part) else { return nil }
                modifiers.append(modifier)
            }
            self.placeholder = placeholder
            self.modifiers = modifiers
        }

        func applyModifiers(to input: String) throws(ExpansionError) -> String {
            var value = input
            do {
                for modifier in modifiers {
                    guard let result = try modifier(value) else { throw ExpansionError.failedModifier }
                    guard result.utf8.count <= maximumExpansionBytes else { throw ExpansionError.sizeLimitExceeded }
                    value = result
                }
            } catch {
                throw error as? ExpansionError ?? .failedModifier
            }
            return value
        }
    }
}
