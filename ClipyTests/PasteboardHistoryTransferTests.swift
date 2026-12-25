//
//  PasteboardHistoryTransferTests.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import Dependencies
import DependenciesTestSupport
import Foundation
import Sharing
import SQLiteData
import Testing
import UniformTypeIdentifiers
@testable import Clipy

@MainActor
@Suite(
    .dependencies {
        try $0.bootstrapDatabase()
        $0.pasteboardHistoryRepository = PasteboardHistoryRepository()
        $0.date.now = Date(timeIntervalSince1970: 1_000_000)
        $0.uuid = .incrementing
    }
)
struct PasteboardHistoryTransferTests {
    let repository = PasteboardHistoryRepository()
    let transfer = PasteboardHistoryTransfer()

    // MARK: - XML file
    @Test
    func readsXMLFile() throws {
        // Leading/trailing whitespace, line breaks and escaped characters are kept.
        let xml = """
        <?xml version="1.0" encoding="utf-8" standalone="no"?>
        <histories>
        \t<history>
        \t\t<content>First</content>
        \t</history>
        \t<history>
        \t\t<content>  indented
        second line\t</content>
        \t</history>
        \t<history>
        \t\t<content>&lt;tag attr=&quot;1&quot;&gt; &amp; &apos;quote&apos;</content>
        \t</history>
        </histories>
        """

        let file = try readXML(Data(xml.utf8))

        #expect(file.contents == ["First", "  indented\nsecond line\t", "<tag attr=\"1\"> & 'quote'"])
    }

    @Test
    func readingXMLFileSkipsEmptyAndUnknownElements() throws {
        let xml = """
        <histories>
            <history><content></content></history>
            <history></history>
            <other><content>Ignored</content></other>
            <history><content>Kept</content></history>
        </histories>
        """

        let file = try readXML(Data(xml.utf8))

        #expect(file.contents == ["Kept"])
    }

    @Test(arguments: [
        "not xml",
        "<folders><folder><title>Snippets</title></folder></folders>"
    ])
    func readingInvalidXMLFileThrows(_ xml: String) {
        #expect(throws: PasteboardHistoryXMLFile.ImportError.invalidDocument) {
            try readXML(Data(xml.utf8))
        }
    }

    @Test
    func exportedXMLFileCanBeRead() async throws {
        let contents = ["Plain", " <xml> & \"quotes\"\nnext line ", "📝"]

        let data = try await exportedData(PasteboardHistoryXMLFile(contents: contents))

        #expect(try readXML(data).contents == contents)
    }

    @Test
    func readingXMLFileRemovesInvalidControlCharacters() throws {
        let xml = "<histories><history><content>A\u{1B}B&#x1B;C\tD</content></history></histories>"

        let file = try readXML(Data(xml.utf8))

        #expect(file.contents == ["ABC\tD"])
    }

    @Test
    func exportedXMLFileWithControlCharactersCanBeRead() async throws {
        let file = PasteboardHistoryXMLFile(contents: ["\u{1B}[31mRed\u{0}", "\u{1B}", "Plain"])

        let data = try await exportedData(file)

        // A history with only control characters becomes empty, so it is skipped.
        #expect(try readXML(data).contents == ["[31mRed", "Plain"])
    }

    // MARK: - Export
    @Test(arguments: [false, true])
    func exportWritesTextHistoriesFromNewestToOldest(reordersClipsAfterPasting: Bool) throws {
        setSettings(reordersClipsAfterPasting: reordersClipsAfterPasting)
        save("Old", updateAt: 100)
        save("New", updateAt: 200)
        let image = try #require(PasteboardContent(assets: [.init(type: .tiff, data: Data([0x00]))]))
        repository.save(id: PasteboardHistory.ID(rawValue: "image"), content: image, updateAt: 300)

        let file = transfer.makeExportFile()

        #expect(file.contents == ["New", "Old"])
    }

    // MARK: - Import
    @Test(arguments: [false, true])
    func importPlacesHistoriesAboveExistingHistoryInFileOrder(reordersClipsAfterPasting: Bool) {
        setSettings(reordersClipsAfterPasting: reordersClipsAfterPasting)
        save("Existing", updateAt: 100)

        let importedCount = transfer.importHistories(from: PasteboardHistoryXMLFile(contents: ["First", "Second"]))

        #expect(importedCount == 2)
        #expect(titles() == ["First", "Second", "Existing"])
        // The first history gets the current time, and each following history one second less.
        #expect(timestamps() == [1_000_000, 999_999, 100])
    }

    @Test
    func importSkipsExistingAndBlankContent() {
        setSettings()
        save("Existing", updateAt: 100)

        let importedCount = transfer.importHistories(
            from: PasteboardHistoryXMLFile(contents: ["Existing", "   ", "New", "New"])
        )

        #expect(importedCount == 1)
        #expect(titles() == ["New", "Existing"])
    }

    @Test
    func importDeletesHistoriesOverLimit() {
        setSettings(maximumHistoryCount: 2)
        save("Existing", updateAt: 100)

        transfer.importHistories(from: PasteboardHistoryXMLFile(contents: ["Newest", "Middle", "Oldest"]))

        #expect(titles() == ["Newest", "Middle"])
    }

    @Test(.timeLimit(.minutes(1)))
    func importNotifiesObserversOnce() async throws {
        setSettings(maximumHistoryCount: 100)
        var counts = [Int]()
        let cancellable = repository.observeHistories().sink { counts.append($0.count) }
        defer { _ = cancellable }
        try await waitUntil { !counts.isEmpty }

        transfer.importHistories(from: PasteboardHistoryXMLFile(contents: (1...50).map { "Item \($0)" }))
        try await waitUntil { counts.last == 50 }

        // One change for the saved histories, and at most one more for deleting histories over the limit.
        #expect(counts.count <= 3)
        #expect(!counts.dropFirst().contains { $0 != 50 })
    }

    @Test
    func importedHistoryCanBePasted() throws {
        transfer.importHistories(from: PasteboardHistoryXMLFile(contents: ["Hello"]))

        let id = try #require(repository.fetchHistoryDetails(sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 1).first?.history.id)
        #expect(repository.fetchContent(id: id)?.stringValue == "Hello")
    }
}

// MARK: - Helpers
private extension PasteboardHistoryTransferTests {
    func setSettings(reordersClipsAfterPasting: Bool = true, maximumHistoryCount: Int = 30) {
        @Shared(.reordersClipsAfterPasting) var reorders
        @Shared(.maximumHistoryCount) var maximum
        $reorders.withLock { $0 = reordersClipsAfterPasting }
        $maximum.withLock { $0 = maximumHistoryCount }
    }

    func readXML(_ data: Data) throws -> PasteboardHistoryXMLFile {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).xml")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        return try PasteboardHistoryXMLFile(contentsOf: url)
    }

    func exportedData(_ file: PasteboardHistoryXMLFile) async throws -> Data {
        let provider = NSItemProvider()
        provider.register(file)
        let (data, error) = await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(for: .xml) { data, error in
                continuation.resume(returning: (data, error))
            }
        }
        if let error { throw error }
        return try #require(data)
    }

    func save(_ string: String, updateAt: Int) {
        guard let content = PasteboardContent(string: string) else { return }
        repository.save(id: PasteboardHistory.ID(rawValue: content.hash), content: content, updateAt: updateAt)
    }

    func histories() -> [PasteboardHistory] {
        @Shared(.reordersClipsAfterPasting) var reordersClipsAfterPasting
        return repository.fetchHistoryDetails(
            sortsByCreatedAt: !reordersClipsAfterPasting,
            includesThumbnailAsset: false,
            limit: 100
        ).map(\.history)
    }

    func titles() -> [String] {
        histories().map(\.title)
    }

    func timestamps() -> [Int] {
        histories().map(\.updateAt)
    }
}
