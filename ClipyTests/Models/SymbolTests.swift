//
//  SymbolTests.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/14.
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

    @MainActor
    @Test(arguments: [
        (Symbol.textAlignLeftBadgePin, Symbol.textAlignLeftBadgeCloud),
        (.chevronLeftSlashChevronRightBadgePin, .chevronLeftSlashChevronRightBadgeCloud),
        (.docTextBadgePin, .docTextBadgeCloud),
        (.docBadgePin, .docBadgeCloud),
        (.linkBadgePin, .linkBadgeCloud),
        (.photoBadgePin, .photoBadgeCloud),
        (.thumbnailPin, .textAlignLeftBadgePin),
        (.thumbnailCloud, .textAlignLeftBadgeCloud)
    ])
    func badgesShareMenuLayout(_ symbol: Symbol, _ reference: Symbol) throws {
        let image = try #require(symbol.image)
        let referenceImage = try #require(reference.image)
        let pointSize = NSFont.menuFont(ofSize: 0).pointSize
        for configuration in [
            NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular),
            NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold, scale: .small)
        ] {
            let badge = try #require(image.withSymbolConfiguration(configuration))
            let expected = try #require(referenceImage.withSymbolConfiguration(configuration))
            #expect(badge.size == expected.size)
            #expect(badge.alignmentRect == expected.alignmentRect)
        }
    }
}
