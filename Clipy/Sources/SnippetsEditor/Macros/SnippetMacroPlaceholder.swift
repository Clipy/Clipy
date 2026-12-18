//
//  SnippetMacroPlaceholder.swift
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
    /// Parses the arguments after a placeholder name, such as ":2" in "history:2".
    struct PlaceholderDefinition {
        let name: String
        let examples: [SnippetMacroCatalog.Example]
        let titleForArguments: ((String) -> LocalizedStringResource)?
        let parse: (Substring) -> Placeholder?

        init(
            _ name: String,
            examples: [SnippetMacroCatalog.Example],
            titleForArguments: ((String) -> LocalizedStringResource)? = nil,
            parse: @escaping (Substring) -> Placeholder?
        ) {
            self.name = name
            self.examples = examples
            self.titleForArguments = titleForArguments
            self.parse = parse
        }

        init(_ name: String, title: LocalizedStringResource, hint: LocalizedStringResource? = nil, placeholder: Placeholder) {
            self.init(name, examples: [.init(title, name, hint: hint)]) { $0.isEmpty ? placeholder : nil }
        }
    }

    /// A parsed placeholder. Its text is evaluated when the template is expanded.
    enum Placeholder {
        case text((Context) -> String?)
        case source(TextSource)
        case cursor

        var supportsModifiers: Bool {
            if case .cursor = self { return false }
            return true
        }
    }
}
