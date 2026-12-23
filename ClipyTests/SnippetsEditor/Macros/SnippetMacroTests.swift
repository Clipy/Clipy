//
//  SnippetMacroTests.swift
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

struct SnippetMacroTests {
    @Test
    func expansionLimitCountsUTF8IncludingSurroundingText() throws {
        let input = String(repeating: "€", count: 349_525) // 1 MiB minus one byte
        let exact = try SnippetMacro.Template("a{{clipboard}}{{cursor}}").expand(clipboard: { input })
        #expect(exact.text.utf8.count == 1_048_576)
        #expect(exact.cursor == 349_526)
        #expect(throws: SnippetMacro.ExpansionError.sizeLimitExceeded) {
            try SnippetMacro.Template("a{{clipboard}}b").expand(clipboard: { input })
        }
    }

    @Test
    func repeatedMacrosShareTheOutputLimit() throws {
        let half = String(repeating: "🍎", count: 131_072)
        let exact = try SnippetMacro.Template("{{clipboard}}{{clipboard}}").expand(clipboard: { half })
        #expect(exact.text.utf8.count == 1_048_576)
        #expect(throws: SnippetMacro.ExpansionError.sizeLimitExceeded) {
            try SnippetMacro.Template("{{clipboard}}/{{history:1}}").expand(history: { _ in [half] }, clipboard: { half })
        }
    }

    @Test
    func sizeLimitAppliesAfterEachModifier() throws {
        let input = String(repeating: "a", count: 1_048_577)
        let result = try SnippetMacro.Template("{{clipboard|length}}").expand(clipboard: { input })
        #expect(result.text == "1048577")
        #expect(throws: SnippetMacro.ExpansionError.sizeLimitExceeded) {
            try SnippetMacro.Template("{{clipboard|uppercase|length}}").expand(clipboard: { input })
        }
    }

    @Test
    func literalOnlySnippetsHaveNoExpansionLimit() throws {
        let large = String(repeating: "x", count: 1_048_577)
        let plain = try SnippetMacro.Template(large).expand()
        #expect(plain.text.utf8.count == large.utf8.count)
        let escaped = try SnippetMacro.Template(large + #"\{{date}}{{unknown}}"#).expand()
        #expect(escaped.text.hasSuffix("{{date}}{{unknown}}"))
        #expect(throws: SnippetMacro.ExpansionError.sizeLimitExceeded) {
            try SnippetMacro.Template(large + "{{clipboard}}").expand(clipboard: {
                Issue.record("The literal prefix already exceeded the limit")
                return ""
            })
        }
    }

    @Test
    func preservesLiteralAndInvalidMacros() throws {
        let invalid = "{{history:0}} {{history:-1}} {{history:999999999999999999999}} {{date:}} {{unknown}} "
            + "{{history:1|typo}} {{history:1|trim|}} {{time"
        let result = try SnippetMacro.Template(#"\{{history:1}} \{{date}} \{{clipboard}} "# + invalid).expand(history: { _ in
            Issue.record("Literal macros must not read history data")
            return nil
        })
        #expect(result.text == "{{history:1}} {{date}} {{clipboard}} " + invalid)
    }

    @Test
    func unavailableTextCancelsTheWholeExpansion() {
        #expect(throws: SnippetMacro.ExpansionError.unavailableText) {
            try SnippetMacro.Template("Before {{history:3}} after").expand()
        }
        #expect(throws: SnippetMacro.ExpansionError.unavailableText) {
            try SnippetMacro.Template("{{clipboard}} {{history:1}}").expand(history: { _ in
                Issue.record("An unavailable clipboard should stop expansion before reading history")
                return nil
            })
        }
    }
}
