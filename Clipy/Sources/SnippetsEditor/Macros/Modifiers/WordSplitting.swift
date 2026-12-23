//
//  WordSplitting.swift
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
    static func words(in value: String) -> [String] {
        value.replacingOccurrences(of: #"(\p{Lu})(\p{Lu}\p{Ll})"#, with: "$1 $2", options: .regularExpression)
            .replacingOccurrences(of: #"([\p{Ll}\d])(\p{Lu})"#, with: "$1 $2", options: .regularExpression)
            .split { !$0.isLetter && !$0.isNumber }
            .map { $0.lowercased() }
    }
}
