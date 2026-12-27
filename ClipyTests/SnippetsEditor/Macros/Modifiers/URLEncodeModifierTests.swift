//
//  URLEncodeModifierTests.swift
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

struct URLEncodeModifierTests {
    @Test
    func escapesReservedCharactersAndUTF8Bytes() throws {
        let template = SnippetMacro.Template("{{history:1|urlencode}}")
        let result = try template.expand(history: { _ in ["Price /&€"] })
        #expect(result.text == "Price%20%2F%26%E2%82%AC")
    }

    @Test
    func escapedBytesCountTowardTheSizeLimit() throws {
        let template = SnippetMacro.Template("{{clipboard|urlencode}}")
        let input = String(repeating: "€", count: 116_508) + "abcd"
        let exact = try template.expand(clipboard: { input })
        #expect(exact.text.utf8.count == 1_048_576)
        #expect(throws: SnippetMacro.ExpansionError.sizeLimitExceeded) {
            try template.expand(clipboard: { input + "x" })
        }
    }
}
