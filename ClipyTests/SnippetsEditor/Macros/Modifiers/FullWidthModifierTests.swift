//
//  FullWidthModifierTests.swift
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

struct FullWidthModifierTests {
    @Test
    func convertsLettersDigitsSpacesAndPunctuation() throws {
        let template = SnippetMacro.Template("{{history:1|fullwidth}}")
        let result = try template.expand(history: { _ in ["Clipy 123!"] })
        #expect(result.text == "Ｃｌｉｐｙ　１２３！")
    }
}
