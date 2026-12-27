//
//  Base64ModifierTests.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/17.
//
//  Copyright © 2015-2026 Clipy Project.
//

import Testing
@testable import Clipy

struct Base64ModifierTests {
    @Test
    func encodesUTF8Bytes() throws {
        let template = SnippetMacro.Template("{{history:1|base64}}")
        let result = try template.expand(history: { _ in ["Hello 👋"] })
        #expect(result.text == "SGVsbG8g8J+Riw==")
    }

    @Test
    func paddingCountsTowardTheSizeLimit() throws {
        let template = SnippetMacro.Template("{{clipboard|base64}}")
        let input = String(repeating: "x", count: 786_432)
        let exact = try template.expand(clipboard: { input })
        #expect(exact.text.utf8.count == 1_048_576)
        #expect(throws: SnippetMacro.ExpansionError.sizeLimitExceeded) {
            try template.expand(clipboard: { input + "x" })
        }
    }
}
