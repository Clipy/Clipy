//
//  SnakeCaseModifierTests.swift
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

struct SnakeCaseModifierTests {
    @Test
    func joinsLowercasedWordsWithUnderscores() throws {
        let template = SnippetMacro.Template("{{history:1|snakecase}}")
        let result = try template.expand(history: { _ in ["HTTPServer-ID"] })
        #expect(result.text == "http_server_id")
    }
}
