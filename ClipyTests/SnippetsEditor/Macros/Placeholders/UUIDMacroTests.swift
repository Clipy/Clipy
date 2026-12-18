//
//  UUIDMacroTests.swift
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

struct UUIDMacroTests {
    @Test
    func generatesDistinctUUIDs() throws {
        let values = try SnippetMacro.Template("{{uuid}} {{uuid}}").expand()
        let identifiers = values.text.split(separator: " ").compactMap { UUID(uuidString: String($0)) }
        #expect(Set(identifiers).count == 2)
    }
}
