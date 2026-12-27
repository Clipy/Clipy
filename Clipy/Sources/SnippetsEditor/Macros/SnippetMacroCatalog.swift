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
        // swiftlint:disable:next nesting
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
        var code: String { parameter.code() }
        var id: String { code }

        init(_ title: LocalizedStringResource, _ code: String) {
            self.init(title, .literal(code))
        }

        init(_ title: LocalizedStringResource, _ parameter: Parameter) {
            self.title = title
            self.parameter = parameter
        }

        func matches(_ query: String) -> Bool {
            query.isEmpty || code.localizedStandardContains(query) || String(localized: title).localizedStandardContains(query)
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

        var title: LocalizedStringResource {
            switch self {
            case .placeholder: .SnippetsEditor.placeholders
            case .modifier: .SnippetsEditor.textConversion
            }
        }

        // Modifiers need a sample input only when inserted from the picker.
        func insertionCode(_ code: String) -> String {
            self == .modifier ? "\(SnippetMacro.PlaceholderDefinition.clipboard.name)|\(code)" : code
        }
    }

    struct Group<Entry>: Identifiable {
        let title: LocalizedStringResource
        let symbol: Symbol
        let kind: Kind
        var entries: [Entry]
        var hint: LocalizedStringResource?
        var id: String { title.key }

        func mapExamples(_ makeExamples: (Entry) -> [Example]) -> Group<Example> {
            Group<Example>(title: title, symbol: symbol, kind: kind, entries: entries.flatMap(makeExamples), hint: hint)
        }
    }

    private static var cursorMacroHelp: LocalizedStringResource {
        switch Accessibility.SettingsPane.current {
        case .accessibility: .SnippetsEditor.cursorMacroHelp
        case .deviceControl: .SnippetsEditor.cursorMacroDeviceControlHelp
        case .protectionOverride: .SnippetsEditor.cursorMacroProtectionOverrideHelp
        }
    }

    private static let placeholderGroups: [Group<SnippetMacro.PlaceholderDefinition>] = [
        .init(
            title: .SnippetsEditor.clipboardAndHistory,
            symbol: .docOnClipboard,
            kind: .placeholder,
            entries: [.clipboard, .history],
            hint: .SnippetsEditor.clipboardInstructions
        ),
        .init(
            title: .SnippetsEditor.dateAndTime,
            symbol: .calendar,
            kind: .placeholder,
            entries: [.date, .weekday, .time, .dateTime, .timestamp],
            hint: .SnippetsEditor.dateMacroHelp
        ),
        .init(
            title: .SnippetsEditor.cursor,
            symbol: .characterCursorIbeam,
            kind: .placeholder,
            entries: [.cursor],
            hint: cursorMacroHelp
        ),
        .init(
            title: .SnippetsEditor.numbersAndIds,
            symbol: .number,
            kind: .placeholder,
            entries: [.random, .uuid]
        )
    ]
    private static let modifierGroups: [Group<SnippetMacro.ModifierDefinition>] = [
        .init(
            title: .SnippetsEditor.editAndCount,
            symbol: .textAlignLeft,
            kind: .modifier,
            entries: [.trim, .replace, .length]
        ),
        .init(
            title: .SnippetsEditor.caseAndWidth,
            symbol: .textformat,
            kind: .modifier,
            entries: [.uppercase, .lowercase, .camelCase, .snakeCase, .kebabCase, .fullWidth, .halfWidth]
        ),
        .init(
            title: .SnippetsEditor.encoding,
            symbol: .link,
            kind: .modifier,
            entries: [.urlEncode, .urlDecode, .base64, .json]
        )
    ]

    static let placeholderDefinitions = placeholderGroups.flatMap(\.entries)
    private static let modifierDefinitions = modifierGroups.flatMap(\.entries)
    private static let placeholderDefinitionsByName = Dictionary(uniqueKeysWithValues: placeholderDefinitions.map { ($0.name, $0) })
    private static let modifierDefinitionsByName = Dictionary(uniqueKeysWithValues: modifierDefinitions.map { ($0.name, $0) })
    static let modifierExamples = modifierDefinitions.map(\.example)

    static let groups = placeholderGroups.map { $0.mapExamples(\.examples) }
        + modifierGroups.map { group in group.mapExamples { [$0.example] } }

    static func groups(matching query: String) -> [Group<Example>] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "{}")))
        guard !search.isEmpty else { return groups }
        let searchesCode = query.contains("{{")
        let includesPipe = search.contains("|")
        return groups.compactMap { group in
            if !searchesCode, String(localized: group.title).localizedStandardContains(search)
                || String(localized: group.kind.title).localizedCaseInsensitiveCompare(search) == .orderedSame {
                return group
            }
            var result = group
            result.entries = group.entries.filter { example in
                includesPipe ? group.kind.insertionCode(example.code).localizedStandardContains(search) : example.matches(search)
            }
            return result.entries.isEmpty ? nil : result
        }
    }

    static func placeholderExamples(matching query: String) -> [Example] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return placeholderDefinitions.compactMap { $0.examples.first } }
        let prefix = query.lowercased()
        var exactPrefixes: [Example] = []
        var otherMatches: [Example] = []
        for example in placeholderDefinitions.flatMap(\.examples) {
            if example.code.lowercased().hasPrefix(prefix) {
                exactPrefixes.append(example)
            } else if example.matches(query) {
                otherMatches.append(example)
            }
        }
        return exactPrefixes + otherMatches
    }

    static func placeholderExample(named name: String, arguments: String) -> Example? {
        guard let definition = placeholderDefinitionsByName[name] else { return nil }
        let trimmed = arguments.trimmingCharacters(in: .whitespaces)
        let code = name + trimmed
        if let match = definition.examples.first(where: { $0.code == code }) {
            return Example(match.title, name + arguments)
        }
        guard let title = definition.titleForArguments?(trimmed) ?? definition.examples.first?.title else { return nil }
        return Example(title, name + arguments)
    }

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
