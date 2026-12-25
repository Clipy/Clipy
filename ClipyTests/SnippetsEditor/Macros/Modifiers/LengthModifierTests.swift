//
//  LengthModifierTests.swift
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

struct LengthModifierTests {
    @Test
    func countsGraphemeClusters() throws {
        let template = SnippetMacro.Template("{{history:1|length}}")
        let result = try template.expand(history: { _ in ["👨‍👩‍👧‍👦A"] })
        #expect(result.text == "2")
    }

    @Test
    func historyLengthMatchesJoinedTextAndRespectsModifierOrder() throws {
        let entries = ["  👨‍👩‍👧‍👦\r", "e\u{301}", "", "Hello\r\n  "]
        let template = SnippetMacro.Template(
            "{{history:2..5| length }}/{{history:2..3|length}}/{{history:3..5|length|length}}/{{history:2..5|trim|length}}"
        )
        let result = try template.expand(history: { _ in entries })
        let all = entries.joined(separator: "\n")
        let first = entries.prefix(2).joined(separator: "\n")
        let last = entries.suffix(3).joined(separator: "\n")
        let trimmed = all.trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(result.text == "\(all.count)/\(first.count)/\(String(last.count).count)/\(trimmed.count)")
    }
}
