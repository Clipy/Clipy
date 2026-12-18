//
//  SnippetMacroCatalog.swift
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

enum SnippetMacroCatalog {
    struct Example: Identifiable {
        enum Parameter {
            case literal(String)
            case number(initial: Int, range: ClosedRange<Int>, format: (Int) -> String)

            func code(number: Int? = nil) -> String {
                switch self {
                case .literal(let value): value
                case let .number(initial, _, format): format(number ?? initial)
                }
            }
        }

        let title: LocalizedStringResource
        let parameter: Parameter
        let hint: LocalizedStringResource?
        var code: String { parameter.code() }
        var id: String { code }

        init(_ title: LocalizedStringResource, _ code: String, hint: LocalizedStringResource? = nil) {
            self.init(title, .literal(code), hint: hint)
        }

        init(_ title: LocalizedStringResource, _ parameter: Parameter, hint: LocalizedStringResource? = nil) {
            self.title = title
            self.parameter = parameter
            self.hint = hint
        }
    }

    enum Kind: CaseIterable {
        case placeholder
        case modifier

        func name(in code: Substring) -> Substring {
            switch self {
            case .placeholder: code.prefix { !":+-".contains($0) }
            case .modifier: code.prefix { $0 != ":" }
            }
        }
    }

    static let placeholderDefinitions: [SnippetMacro.PlaceholderDefinition] = [
        .clipboard, .history,
        .date, .weekday, .time, .dateTime, .timestamp,
        .cursor,
        .random, .uuid
    ]
    private static let modifierDefinitions: [SnippetMacro.ModifierDefinition] = [
        .trim, .replace, .length,
        .uppercase, .lowercase, .camelCase, .snakeCase, .kebabCase, .fullWidth, .halfWidth,
        .urlEncode, .urlDecode, .base64, .json
    ]
    private static let placeholderDefinitionsByName = Dictionary(uniqueKeysWithValues: placeholderDefinitions.map { ($0.name, $0) })
    private static let modifierDefinitionsByName = Dictionary(uniqueKeysWithValues: modifierDefinitions.map { ($0.name, $0) })

    static func parsePlaceholder(_ expression: String) -> SnippetMacro.Placeholder? {
        let name = Kind.placeholder.name(in: expression[...])
        guard let definition = placeholderDefinitionsByName[String(name)] else { return nil }
        return definition.parse(expression[name.endIndex...])
    }

    static func parseModifier(_ expression: Substring) -> SnippetMacro.Modifier? {
        // Whitespace after the first colon belongs to the literal arguments.
        let name = Kind.modifier.name(in: expression)
        guard let definition = modifierDefinitionsByName[name.trimmingCharacters(in: .whitespaces)] else { return nil }
        return definition.parse(expression[name.endIndex...])
    }
}
