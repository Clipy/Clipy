//
//  SnippetMacroModifier.swift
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
    /// Parses the arguments after a modifier name, such as ":foo:bar" in "replace:foo:bar".
    struct ModifierDefinition {
        let name: String
        let example: SnippetMacroCatalog.Example
        let parse: (Substring) -> Modifier?

        init(_ name: String, example: SnippetMacroCatalog.Example, parse: @escaping (Substring) -> Modifier?) {
            self.name = name
            self.example = example
            self.parse = parse
        }

        init(_ name: String, title: LocalizedStringResource, apply: @escaping Modifier) {
            self.init(name, example: .init(title, name)) { $0.isEmpty ? apply : nil }
        }
    }

    typealias Modifier = (String) throws -> String?
}
