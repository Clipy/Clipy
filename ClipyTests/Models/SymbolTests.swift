//
//  SymbolTests.swift
//  Clipy
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import Testing
@testable import Clipy

struct SymbolTests {
    @Test(arguments: Symbol.allCases)
    func loadsSymbolImage(_ symbol: Symbol) throws {
        let image = try #require(symbol.image)
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        #expect(image.withSymbolConfiguration(configuration) != nil)
    }
}
