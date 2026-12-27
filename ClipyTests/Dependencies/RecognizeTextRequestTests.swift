//
//  RecognizeTextRequestTests.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/12.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import Dependencies
import DependenciesTestSupport
import Testing
@testable import Clipy

@MainActor
@Suite(.dependencies { $0 = .live })
struct RecognizeTextRequestTests {
    @Dependency(\.recognizeTextRequest)
    private var recognizeTextRequest

    @Test
    func performRecognizesTextInImage() throws {
        let image = renderedTextImage(text: "CLIPY 12345")
        let data = try #require(image.tiffRepresentation)

        try withKnownIssue("Vision OCR fails on macOS 27.") {
            let text = try recognizeTextRequest.perform(data)
            #expect(text.contains("12345"))
        } when: {
            ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27
        }
    }
}

private extension RecognizeTextRequestTests {
    func renderedTextImage(text: String) -> NSImage {
        let size = NSSize(width: 480, height: 120)
        let image = NSImage(size: size)
        image.lockFocus()
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 48, weight: .bold),
            .foregroundColor: NSColor.black
        ]
        (text as NSString).draw(at: NSPoint(x: 24, y: 32), withAttributes: attributes)
        image.unlockFocus()
        return image
    }
}
