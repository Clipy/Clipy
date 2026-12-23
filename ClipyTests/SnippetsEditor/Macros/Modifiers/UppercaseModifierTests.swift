//
//  UppercaseModifierTests.swift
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

struct UppercaseModifierTests {
    @Test
    func uppercasesLettersAndKeepsOtherCharacters() throws {
        let template = SnippetMacro.Template("{{history:1|uppercase}}")
        let result = try template.expand(history: { _ in ["ClipY 123!"] })
        #expect(result.text == "CLIPY 123!")
    }
}
