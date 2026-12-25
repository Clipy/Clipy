//
//  Base64Modifier.swift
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
    static let base64 = Self("base64", title: .SnippetsEditor.base64Encoding) { value in
        // Three input bytes produce four Base64 characters, including padding for a partial group.
        guard value.utf8.count <= SnippetMacro.maximumExpansionBytes / 4 * 3 else {
            throw SnippetMacro.ExpansionError.sizeLimitExceeded
        }
        return Data(value.utf8).base64EncodedString()
    }
}
