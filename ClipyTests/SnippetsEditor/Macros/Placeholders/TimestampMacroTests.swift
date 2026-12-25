//
//  TimestampMacroTests.swift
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

struct TimestampMacroTests {
    @Test
    func generatedTextIsEvaluatedAgainOnEveryPaste() throws {
        let template = SnippetMacro.Template("{{timestamp}}")
        for time in [0, 1, 42] {
            let result = try template.expand(now: Date(timeIntervalSince1970: TimeInterval(time)))
            #expect(result.text == String(time))
        }
    }
}
