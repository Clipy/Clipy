//
//  CursorMacroTests.swift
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

struct CursorMacroTests {
    @Test
    func cursorUsesUTF16AndNeverScansResolvedText() throws {
        let result = try SnippetMacro.Template("🍎 {{clipboard}}{{cursor}} / {{history:1}}").expand(
            history: { _ in ["{{date}}"] },
            clipboard: { "{{cursor}}📝" }
        )
        #expect(result.text == "🍎 {{cursor}}📝 / {{date}}")
        #expect(result.cursor == "🍎 {{cursor}}📝".utf16.count)
    }

    @Test
    func duplicateCursorsFailExpansion() {
        #expect(throws: SnippetMacro.ExpansionError.duplicateCursor) {
            try SnippetMacro.Template("{{cursor}}{{cursor}}").expand()
        }
    }

    @Test
    func cursorWithModifierStaysLiteral() throws {
        let template = "{{cursor|trim}}"
        let result = try SnippetMacro.Template(template).expand()
        #expect(result.text == template)
        #expect(result.cursor == nil)
    }
}
