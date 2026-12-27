//
//  URLDecodeModifierTests.swift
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

struct URLDecodeModifierTests {
    @Test
    func decodesEscapedUTF8Bytes() throws {
        let template = SnippetMacro.Template("{{history:1|urldecode}}")
        let result = try template.expand(history: { _ in ["%E2%82%AC%20per%20item"] })
        #expect(result.text == "€ per item")
    }

    @Test
    func rejectsInvalidPercentEscapes() {
        #expect(throws: SnippetMacro.ExpansionError.failedModifier) {
            try SnippetMacro.Template("{{history:1|urldecode}}").expand(history: { _ in ["%zz"] })
        }
    }
}
