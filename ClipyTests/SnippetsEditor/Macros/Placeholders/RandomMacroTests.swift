//
//  RandomMacroTests.swift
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

struct RandomMacroTests {
    @Test
    func randomValuesRespectBoundsAndLists() throws {
        let result = try SnippetMacro.Template("{{random:-3..-1}} {{random:red, blue, green}}").expand()
        let fields = result.text.split(separator: " ")
        let number = try #require(fields.first.flatMap { Int($0) })
        #expect((-3 ... -1).contains(number))
        #expect(["red", "blue", "green"].contains(fields.last))
    }

    @Test(arguments: ["{{random:2..1}}", "{{random:}}", "{{random:one,,two}}"])
    func rejectsReversedRangesAndEmptyChoices(_ template: String) throws {
        let result = try SnippetMacro.Template(template).expand()
        #expect(result.text == template)
        #expect(result.cursor == nil)
    }
}
