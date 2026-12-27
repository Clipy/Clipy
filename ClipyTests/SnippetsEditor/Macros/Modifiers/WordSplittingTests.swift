//
//  WordSplittingTests.swift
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

struct WordSplittingTests {
    @Test
    func splitsAcronymsCaseChangesAndSeparators() {
        let words = SnippetMacro.ModifierDefinition.words(in: "HTTPServer_ID 2Words-helloWorld")
        #expect(words == ["http", "server", "id", "2", "words", "hello", "world"])
    }
}
