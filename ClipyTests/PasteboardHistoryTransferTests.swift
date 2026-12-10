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

    // MARK: - Parse
    @Test
    func parseFileWithoutDates() throws {
        // Contents only, with leading/trailing whitespace, line breaks and escaped characters.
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

        let entries = try PasteboardHistoryTransfer.parse(Data(xml.utf8))

        #expect(entries == [
            .init(content: "First", createdAt: nil, updateAt: nil),
            .init(content: "  indented\nsecond line\t", createdAt: nil, updateAt: nil),
            .init(content: "<tag attr=\"1\"> & 'quote'", createdAt: nil, updateAt: nil)
        ])
    }

    @Test
    func parseSkipsEmptyAndUnknownElements() throws {
        let xml = """
        <histories>
            <history><content></content></history>
            <history></history>
            <other><content>Ignored</content></other>
            <history createdAt="10" updateAt="20"><content>Kept</content></history>
        </histories>
        """

        let entries = try PasteboardHistoryTransfer.parse(Data(xml.utf8))

        #expect(entries == [.init(content: "Kept", createdAt: 10, updateAt: 20)])
    }

    @Test(arguments: [
        "not xml",
        "<folders><folder><title>Snippets</title></folder></folders>"
    ])
    func parseRejectsInvalidDocument(_ xml: String) {
        #expect(throws: PasteboardHistoryTransfer.TransferError.invalidDocument) {
            try PasteboardHistoryTransfer.parse(Data(xml.utf8))
        }
    }

    @Test
    func documentRoundTrip() throws {
        let entries: [PasteboardHistoryTransfer.Entry] = [
            .init(content: "Plain", createdAt: 1, updateAt: 2),
            .init(content: " <xml> & \"quotes\"\nnext line ", createdAt: 3, updateAt: 4),
            .init(content: "No dates", createdAt: nil, updateAt: nil)
        ]

        let document = PasteboardHistoryTransfer.makeDocument(entries: entries)

        #expect(try PasteboardHistoryTransfer.parse(Data(document.xml.utf8)) == entries)
    }

    // MARK: - Export
    @Test
    func exportWritesTextHistoriesFromOldestToNewest() throws {
        setSettings(reordersClipsAfterPasting: true)
        save("Old", updateAt: 100)
        save("New", updateAt: 200)
        let image = try #require(PasteboardContent(assets: [.init(type: .tiff, data: Data([0x00]))]))
        repository.save(id: PasteboardHistory.ID(rawValue: "image"), content: image, updateAt: 300)

        let entries = try PasteboardHistoryTransfer.parse(transfer.exportData())

        #expect(entries == [
            .init(content: "Old", createdAt: 100, updateAt: 100),
            .init(content: "New", createdAt: 200, updateAt: 200)
        ])
    }

    // MARK: - Import
    @Test
    func importFileWithoutDatesKeepsOrderBelowExistingHistory() throws {
        setSettings(reordersClipsAfterPasting: true)
        save("Existing", updateAt: 2_000_000)
        let xml = """
        <histories>
            <history><content>First</content></history>
            <history><content>Second</content></history>
        </histories>
        """

        let importedCount = try transfer.importData(Data(xml.utf8))

        #expect(importedCount == 2)
        #expect(titles() == ["Existing", "Second", "First"])
        // Without dates, histories are placed just before "now" in file order.
        #expect(timestamps() == [2_000_000, 999_999, 999_998])
    }

    @Test(arguments: [false, true])
    func importUsesDateMatchingSortOrder(reordersClipsAfterPasting: Bool) throws {
        setSettings(reordersClipsAfterPasting: reordersClipsAfterPasting)
        let xml = """
        <histories>
            <history createdAt="100" updateAt="300"><content>A</content></history>
            <history createdAt="200" updateAt="250"><content>B</content></history>
        </histories>
        """

        try transfer.importData(Data(xml.utf8))

        if reordersClipsAfterPasting {
            #expect(titles() == ["A", "B"])
            #expect(timestamps() == [300, 250])
        } else {
            #expect(titles() == ["B", "A"])
            #expect(timestamps() == [200, 100])
        }
    }

    @Test
    func importSkipsExistingAndBlankContent() throws {
        setSettings()
        save("Existing", updateAt: 100)
        let xml = """
        <histories>
            <history><content>Existing</content></history>
            <history><content>   </content></history>
            <history><content>New</content></history>
            <history><content>New</content></history>
        </histories>
        """

        let importedCount = try transfer.importData(Data(xml.utf8))

        #expect(importedCount == 1)
        #expect(Set(titles()) == ["Existing", "New"])
    }

    @Test
    func importDeletesHistoriesOverLimit() throws {
        setSettings(reordersClipsAfterPasting: true, maximumHistoryCount: 2)
        let xml = """
        <histories>
            <history updateAt="1"><content>Oldest</content></history>
            <history updateAt="2"><content>Middle</content></history>
            <history updateAt="3"><content>Newest</content></history>
        </histories>
        """

        try transfer.importData(Data(xml.utf8))

        #expect(titles() == ["Newest", "Middle"])
    }

    @Test(.timeLimit(.minutes(1)))
    func importNotifiesObserversOnce() async throws {
        setSettings(maximumHistoryCount: 100)
        var counts = [Int]()
        let cancellable = repository.observeHistories().sink { counts.append($0.count) }
        defer { _ = cancellable }
        try await waitUntil { !counts.isEmpty }
        let xml = "<histories>" + (1...50).map { "<history><content>Item \($0)</content></history>" }.joined() + "</histories>"

        try transfer.importData(Data(xml.utf8))
        try await waitUntil { counts.last == 50 }

        // One change for the saved histories, and at most one more for deleting histories over the limit.
        #expect(counts.count <= 3)
        #expect(!counts.dropFirst().contains { $0 != 50 })
    }

    @Test
    func importedHistoryCanBePasted() throws {
        try transfer.importData(Data("<histories><history><content>Hello</content></history></histories>".utf8))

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
