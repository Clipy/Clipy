//
//  HistoryMacroTests.swift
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

struct HistoryMacroTests {
    @Test
    func historyLimitUsesOnlyValidUnescapedReferences() {
        #expect(SnippetMacro.Template("{{date}} {{clipboard}}").historyLimit == 0)
        #expect(SnippetMacro.Template("{{history:1}}").historyLimit == 1)
        let template = SnippetMacro.Template(#"{{history:2..5|trim}} {{history:3}} \{{history:55}} {{history:99|typo}}"#)
        #expect(template.historyLimit == 5)
        #expect(SnippetMacro.Template("{{history:1..\(Int.max)}}").historyLimit == Int.max)
    }

    @Test
    func readsOnlyReferencedTextOnceAndNeverExpandsValues() throws {
        var reads: [IndexSet] = []
        let template = SnippetMacro.Template("👋{{history:1|trim|uppercase}}/{{history:2}}/{{history:1 | lowercase}}")
        let result = try template.expand(history: { indices in
            reads.append(indices)
            return [" Test ", "{{uuid}}\n$1\\"]
        })
        #expect(reads == [IndexSet(integersIn: 0...1)])
        #expect(result.text == "👋TEST/{{uuid}}\n$1\\/ test ")
    }

    @Test
    func historyRangeResolvesOnceAndDoesNotSkipGaps() throws {
        var reads: [IndexSet] = []
        let result = try SnippetMacro.Template("{{history:2..4|uppercase}} {{history:2..4}}").expand(history: { indices in
            reads.append(indices)
            return ["a", "b", "c"]
        })
        #expect(result.text == "A\nB\nC a\nb\nc")
        #expect(reads == [IndexSet(integersIn: 1...3)])
        #expect(throws: SnippetMacro.ExpansionError.unavailableText) {
            try SnippetMacro.Template("{{history:1..3}}").expand(history: { _ in ["a", "c"] })
        }
    }

    @Test
    func overlappingRangesFetchOnlyReferencedItemsInOneBatch() throws {
        let template = SnippetMacro.Template(
            #"{{history:6..7|uppercase}}/{{history:2..3}}/{{history:5..6}}/{{history:3}}/\{{history:4}}"#
        )
        var reads: [IndexSet] = []
        let result = try template.expand(history: { indices in
            reads.append(indices)
            return indices.map { "item\($0 + 1)" }
        })
        #expect(reads == [IndexSet([1, 2, 4, 5, 6])])
        #expect(result.text == "ITEM6\nITEM7/item2\nitem3/item5\nitem6/item3/{{history:4}}")
    }

    @Test(arguments: [
        "{{history:1..}}", "{{history:1..999999999999999999999}}",
        "{{history:4..1}}", "{{history:0..2}}", "{{history:2...5}}"
    ])
    func rejectsInvalidRanges(_ template: String) throws {
        let result = try SnippetMacro.Template(template).expand()
        #expect(result.text == template)
        #expect(result.cursor == nil)
    }
}
