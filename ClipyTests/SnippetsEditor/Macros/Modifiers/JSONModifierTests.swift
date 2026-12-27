//
//  JSONModifierTests.swift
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

struct JSONModifierTests {
    @Test
    func quotesAndEscapesTextWithoutEscapingSlashes() throws {
        let template = SnippetMacro.Template("{{history:1|json}}")
        let result = try template.expand(history: { _ in ["\"a\"\n/"] })
        #expect(result.text == #""\"a\"\n/""#)
    }

    @Test
    func quotesAndEscapesCountTowardTheSizeLimit() throws {
        let template = SnippetMacro.Template("{{clipboard|json}}")
        let input = String(repeating: "\n", count: 524_287)
        let exact = try template.expand(clipboard: { input })
        #expect(exact.text.utf8.count == 1_048_576)
        #expect(throws: SnippetMacro.ExpansionError.sizeLimitExceeded) {
            try template.expand(clipboard: { input + "x" })
        }
    }
}
