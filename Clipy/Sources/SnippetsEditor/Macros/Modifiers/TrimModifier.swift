//
//  TrimModifier.swift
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
    static let trim = Self("trim", title: .SnippetsEditor.trim) {
        $0.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
