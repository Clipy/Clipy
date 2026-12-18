//
//  ReplaceModifierTests.swift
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

struct ReplaceModifierTests {
    @Test(arguments: [
        ("replace:a:b:c", "aba", "b:cbb:c"),
        ("replace:a:", "aba", "b"),
        ("replace:_: ", "a_b", "a b"),
        ("replace: :_", "a b", "a_b"),
        ("replace:_: x ", "a_b", "a x b"),
        (" replace :_:  | uppercase ", "a_b", "A  B"),
        ("replace:_:\t", "a_b", "a\tb")
    ])
    func preservesLiteralArguments(modifier: String, input: String, expected: String) throws {
        let template = SnippetMacro.Template("{{history:1|\(modifier)}}")
        let result = try template.expand(history: { _ in [input] })
        #expect(result.text == expected)
    }

    @Test(arguments: ["{{clipboard|replace}}", "{{clipboard|replace:foo}}"])
    func rejectsMissingArguments(_ template: String) throws {
        let result = try SnippetMacro.Template(template).expand()
        #expect(result.text == template)
        #expect(result.cursor == nil)
    }

    @Test
    func emptySearchTextDoesNotReadHistory() throws {
        let input = "{{history:1|replace::foo}}"
        let result = try SnippetMacro.Template(input).expand(history: { _ in
            Issue.record("Invalid modifier should not resolve the source")
            return nil
        })
        #expect(result.text == input)
    }

    @Test(arguments: [("x", "x"), ("é", "e\u{301}")])
    func replacementLimitCountsMatchesAndUnchangedBytes(target: String, match: String) throws {
        let replacement = String(repeating: "🍎", count: 256)
        let input = String(repeating: match, count: 1024)
        let template = SnippetMacro.Template("{{clipboard|replace:\(target):\(replacement)}}")
        let exact = try template.expand(clipboard: { input })
        #expect(exact.text.utf8.count == 1_048_576)
        #expect(throws: SnippetMacro.ExpansionError.sizeLimitExceeded) {
            try template.expand(clipboard: { input + "!" })
        }
        let noMatches = try template.expand(clipboard: { String(repeating: "y", count: 2048) })
        #expect(noMatches.text.utf8.count == 2048)
    }
}
