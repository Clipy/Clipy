//
//  URLEncodeModifier.swift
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
    static let urlEncode = Self("urlencode", title: .SnippetsEditor.encodeUrl) { value in
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        if value.utf8.count > SnippetMacro.maximumExpansionBytes / 3 {
            // Each escaped byte becomes a three-byte %XX sequence.
            var size = 0
            for byte in value.utf8 {
                size += allowed.contains(UnicodeScalar(byte)) ? 1 : 3
                guard size <= SnippetMacro.maximumExpansionBytes else { throw SnippetMacro.ExpansionError.sizeLimitExceeded }
            }
        }
        return value.addingPercentEncoding(withAllowedCharacters: allowed)
    }
}
