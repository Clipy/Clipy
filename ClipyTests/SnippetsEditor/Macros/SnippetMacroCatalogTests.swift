//
//  SnippetMacroCatalogTests.swift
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
import Testing
@testable import Clipy

struct SnippetMacroCatalogTests {
    private func completions(for partial: String) -> [String] {
        guard let completion = SnippetMacroCompletion(in: partial, at: partial.utf16.count) else { return [] }
        return completion.suggestions.map(completion.replacement)
    }

    @Test
    func initialSuggestionsShowOneEntryPerPlaceholder() {
        let suggestions = completions(for: "{{")
        #expect(suggestions.count == SnippetMacroCatalog.placeholderDefinitions.count)
        #expect(Set(suggestions).count == suggestions.count)
        #expect(suggestions.contains("{{clipboard}}"))
        #expect(!suggestions.contains { $0.contains("|") })
        #expect(completions(for: "{{date").contains("{{date+1w}}"))
        #expect(completions(for: "{{clip").first == "{{clipboard}}")
        #expect(completions(for: "{{cur").first == "{{cursor}}")
    }

    @Test
    func placeholderSearchIgnoresSurroundingWhitespace() {
        #expect(completions(for: "{{  ") == completions(for: "{{"))
        #expect(completions(for: "{{ hist") == completions(for: "{{hist"))
        #expect(completions(for: "{{\tdate ") == completions(for: "{{date"))
    }

    @Test
    func modifiersAreOfferedAfterValidExpressions() {
        let prefix = "{{history:3|trim|"
        #expect(completions(for: prefix) == SnippetMacroCatalog.modifierExamples.map { prefix + $0.code + "}}" })
        #expect(completions(for: prefix + "up") == ["{{history:3|trim|uppercase}}"])
        #expect(completions(for: "{{clipboard|trim|up") == ["{{clipboard|trim|uppercase}}"])
        #expect(completions(for: "{{clipboard|replace:_: |up") == ["{{clipboard|replace:_: |uppercase}}"])
        #expect(completions(for: "{{history:1|tr") == ["{{history:1|trim}}"])
        #expect(completions(for: "{{clipboard|tr") == ["{{clipboard|trim}}"])
        #expect(completions(for: "{{ history:2 | replace:a:b | tr") == ["{{ history:2 | replace:a:b |trim}}"])
    }

    @Test(arguments: [
        "history:0", "history:3..2", "date+10000d", "clipboard:1", "random:3..1",
        "cursor", "unknown", "uuid:extra", "clipboard|typo", "clipboard|trim|", "history:1|replace::b"
    ])
    func invalidPrefixesNeverOfferModifiers(_ prefix: String) {
        #expect(completions(for: "{{" + prefix + "|").isEmpty)
        #expect(completions(for: "{{" + prefix + "|tr").isEmpty)
    }

    @Test(arguments: [("{{curs", "or|trim}}"), ("{{hi", "story:1|typo}}"), ("{{clipboard|tr", "im|typo}}")])
    func completionsMustAlsoAcceptTheRemainingModifiers(_ left: String, _ right: String) throws {
        let completion = try #require(SnippetMacroCompletion(in: left + right, at: left.utf16.count))
        #expect(completion.suggestions.isEmpty)
    }

    @Test(arguments: [
        ("{{hist", ":24|trim}}", "history:24"),
        ("{{hi", "story:2..4}}", "history:2..4"),
        ("{{da", "te+2M:endOfMonth:yyyyMMdd}}", "date+2M:endOfMonth:yyyyMMdd"),
        ("{{rand", "om:red,blue,green}}", "random:red,blue,green"),
        ("{{clipboard|rep", ":old:new:more|trim}}", "replace:old:new:more")
    ])
    func completionShowsExistingArgumentsOnce(_ left: String, _ right: String, _ expected: String) throws {
        let completion = try #require(SnippetMacroCompletion(in: left + right, at: left.utf16.count))
        let codes = completion.suggestions.map(\.code)
        #expect(codes.first == expected)
        #expect(Set(codes).count == codes.count)
    }

    @Test(arguments: [
        ("{{da", "te+1w}}", "date+1w", "Next Week"),
        ("{{ da", "te+1w }}", "date+1w ", "Next Week"),
        ("{{", "date+1w|trim}}", "date+1w", "Next Week"),
        ("{{da", "te-3d}}", "date-3d", "Day Offset"),
        ("{{da", "te+2w}}", "date+2w", "Date"),
        ("{{ti", "me+1h}}", "time+1h", "Time"),
        ("{{da", "te:endOfMonth}}", "date:endOfMonth", "End of Month"),
        ("{{da", "te+2M:endOfMonth:yyyy-MM-dd}}", "date+2M:endOfMonth:yyyy-MM-dd", "End of Month"),
        ("{{da", "te:yyyy/MM/dd}}", "date:yyyy/MM/dd", "Custom Date"),
        ("{{rand", "om:A,B,C}}", "random:A,B,C", "Random Item"),
        ("{{rand", "om:red,blue}}", "random:red,blue", "Random Item"),
        ("{{rand", "om:-5..10}}", "random:-5..10", "Random Number"),
        ("{{ hist", "ory:2..4|trim}}", "history:2..4", "History Range"),
        ("{{hist", "ory:24}}", "history:24", "History Position"),
        ("{{clipboard|rep", "lace:_: |trim}}", "replace:_: ", "Replace Text")
    ])
    func completionTitleMatchesRestoredArguments(_ left: String, _ right: String, _ code: String, _ title: String) throws {
        let completion = try #require(SnippetMacroCompletion(in: left + right, at: left.utf16.count))
        let suggestion = try #require(completion.suggestions.first { $0.code == code })
        #expect(suggestion.title.key == title)
    }

    @Test(arguments: [
        ("{{hist", ":0}}"), ("{{history:1", "2|trim}}"), ("{{clipboard|rep", "::new}}"),
        ("{{clipboard|replace:foo:", "custom}}"), ("{{clipboard|replace:foo:", "}}")
    ])
    func completionDoesNotOverwriteInvalidOrPartiallyEditedArguments(_ left: String, _ right: String) {
        let completion = SnippetMacroCompletion(in: left + right, at: left.utf16.count)
        #expect(completion?.suggestions.isEmpty ?? true)
    }
}
