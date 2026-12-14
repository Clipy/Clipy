//
//  TextRecognizerTests.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/07/10.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import Dependencies
import DependenciesTestSupport
import SQLiteData
import Testing
@testable import Clipy

@MainActor
@Suite(
    .dependencies {
        try $0.bootstrapDatabase()
        $0.recognizeTextRequest.perform = { _ in "CLIPY 12345" }
    }
)
struct TextRecognizerTests {
    let repository: PasteboardHistoryRepository
    let textRecognizer: TextRecognizer

    init() {
        let repository = PasteboardHistoryRepository()
        self.repository = repository
        self.textRecognizer = withDependencies {
            $0.pasteboardHistoryRepository = repository
        } operation: {
            TextRecognizer()
        }
    }

    @Test
    func recognizeTextIfNeededStoresRecognizedText() async throws {
        let text = try await recognizeImage()
        #expect(text == "CLIPY 12345")
    }

    @Test(.dependency(\.recognizeTextRequest.perform, { @Sendable _ in "" }))
    func recognizeTextIfNeededStoresEmptyTextForImagesWithoutText() async throws {
        let text = try await recognizeImage()
        #expect(text == "")
    }

    @Test(.dependency(\.recognizeTextRequest.perform, { @Sendable _ in throw CocoaError(.fileReadCorruptFile) }))
    func recognizeTextIfNeededStoresEmptyTextWhenRecognitionFails() async throws {
        let text = try await recognizeImage()
        #expect(text == "")
    }

    @Test(.dependency(\.recognizeTextRequest.perform, { @Sendable _ in String(repeating: "a", count: 10_000) + "b" }))
    func recognizeTextIfNeededLimitsTextToTenThousandCharacters() async throws {
        let text = try await recognizeImage()
        #expect(text == String(repeating: "a", count: 10_000))
    }

    @Test
    func recognizeTextIfNeededSkipsAlreadyRecognizedHistories() async throws {
        let recognizedID = try saveImage(color: .red)
        repository.updateOCRText(id: recognizedID, ocrText: "Already Recognized")
        let pendingID = try saveImage(updateAt: 2)

        textRecognizer.recognizeTextIfNeeded(id: recognizedID)
        textRecognizer.recognizeTextIfNeeded(id: pendingID)

        try await waitUntil { self.repository.fetchHistory(id: pendingID)?.ocrText != nil }
        #expect(repository.fetchHistory(id: recognizedID)?.ocrText == "Already Recognized")
    }

    @Test
    func recognizeTextIfNeededLeavesHistoriesWithoutImagesUnrecognized() async throws {
        let textContent = try #require(
            PasteboardContent(assets: [PasteboardContent.Asset(type: .string, data: Data("Hello".utf8))])
        )
        let textID = PasteboardHistory.ID(rawValue: textContent.hash)
        repository.save(id: textID, content: textContent, updateAt: 1)
        let imageID = try saveImage(updateAt: 2)

        textRecognizer.recognizeTextIfNeeded(id: textID)
        textRecognizer.recognizeTextIfNeeded(id: imageID)

        try await waitUntil { self.repository.fetchHistory(id: imageID)?.ocrText != nil }
        let textHistory = try #require(repository.fetchHistory(id: textID))
        #expect(textHistory.ocrText == nil)
    }
}

private extension TextRecognizerTests {
    func recognizeImage() async throws -> String {
        let id = try saveImage()
        textRecognizer.recognizeTextIfNeeded(id: id)
        try await waitUntil { self.repository.fetchHistory(id: id)?.ocrText != nil }
        return try #require(repository.fetchHistory(id: id)?.ocrText)
    }

    func saveImage(color: NSColor = .blue, updateAt: Int = 1) throws -> PasteboardHistory.ID {
        let image = NSImage.create(with: color, size: NSSize(width: 64, height: 64))
        let content = try #require(PasteboardContent(image: image))
        let id = PasteboardHistory.ID(rawValue: content.hash)
        repository.save(id: id, content: content, updateAt: updateAt)
        return id
    }
}
