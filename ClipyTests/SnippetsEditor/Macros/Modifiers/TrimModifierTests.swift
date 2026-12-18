//
//  TrimModifierTests.swift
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

struct TrimModifierTests {
    @Test
    func removesOnlySurroundingWhitespaceAndNewlines() throws {
        let template = SnippetMacro.Template("{{history:1|trim}}")
        let result = try template.expand(history: { _ in [" \tClipy  Test\n "] })
        #expect(result.text == "Clipy  Test")
    }
}
