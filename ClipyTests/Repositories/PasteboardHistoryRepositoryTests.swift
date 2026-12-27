//
//  PasteboardHistoryRepositoryTests.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/05/28.
//
//  Copyright © 2015-2026 Clipy Project.
//

// swiftlint:disable file_length

import AppKit
import Combine
import Dependencies
import DependenciesTestSupport
import SQLiteData
import Testing
@testable import Clipy

@MainActor
@Suite(
    .dependencies {
        try $0.bootstrapDatabase()
        $0.date.now = Date(timeIntervalSince1970: 1_000_000)
    }
)
struct PasteboardHistoryRepositoryTests { // swiftlint:disable:this type_body_length
    let repository: PasteboardHistoryRepository

    init() {
        self.repository = PasteboardHistoryRepository()
    }

    @Test(.timeLimit(.minutes(1)))
    func observeHistories() async throws {
        var histories = [[PasteboardHistory]]()
        let cancellable = repository.observeHistories().sink { value in
            histories.append(value)
        }
        defer { _ = cancellable }

        try await waitUntil { histories.count >= 1 }

        let content = try #require(PasteboardContent("First"))
        let id = PasteboardHistory.ID(rawValue: content.hash)
        repository.save(id: id, content: content, updateAt: 1)
        try await waitUntil { histories.count >= 2 }

        let content2 = try #require(PasteboardContent("Second"))
        let id2 = PasteboardHistory.ID(rawValue: content2.hash)
        repository.save(id: id2, content: content2, updateAt: 2)
        try await waitUntil { histories.count >= 3 }

        repository.deleteHistory(id: id)
        try await waitUntil { histories.count >= 4 }

        let first = PasteboardHistory(id: id, contentHash: content.hash, title: "First", updateAt: 1)
        let second = PasteboardHistory(id: id2, contentHash: content2.hash, title: "Second", updateAt: 2)
        #expect(histories == [[], [first], [second, first], [second]])
    }

    @Test
    func saveAndFetchHistory() throws {
        #expect(repository.fetchHistoryDetails(sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 10).isEmpty)

        let content = try #require(PasteboardContent("Hello"))
        let id = PasteboardHistory.ID(rawValue: content.hash)
        let history = PasteboardHistory(id: id, contentHash: content.hash, title: "Hello", updateAt: 1)

        repository.save(id: id, content: content, updateAt: 1)

        #expect(repository.fetchHistory(id: id) == history)
        #expect(repository.fetchContent(id: id) == content)
        #expect(
            repository.fetchHistoryDetails(sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 10) == [
                PasteboardHistoryDetail(history: history, thumbnailAsset: nil)
            ]
        )
    }

    @Test
    func fetchHistoryIDReturnsMostRecentlyUpdatedHistory() throws {
        let content = try #require(PasteboardContent("Same"))
        let hashID = PasteboardHistory.ID(rawValue: content.hash)
        let uuidID = PasteboardHistory.ID(rawValue: UUID().uuidString)

        repository.save(id: hashID, content: content, updateAt: 1)
        repository.save(id: uuidID, content: content, updateAt: 2)
        #expect(repository.fetchHistoryID(contentHash: content.hash) == uuidID)

        repository.save(id: hashID, content: content, updateAt: 3)
        #expect(repository.fetchHistoryID(contentHash: content.hash) == hashID)
    }

    @Test
    func fetchContentReturnsNilForMissingHistory() {
        #expect(repository.fetchContent(id: PasteboardHistory.ID(rawValue: "missing")) == nil)
    }

    @Test
    func fetchContentPreservesAssetOrder() throws {
        @Dependency(\.defaultDatabase) var database

        let content = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .fileURL, data: Data("file1".utf8)),
                    PasteboardContent.Asset(type: .string, data: Data("Hello".utf8)),
                    PasteboardContent.Asset(type: .fileURL, data: Data("file2".utf8))
                ]
            )
        )
        let id = PasteboardHistory.ID(rawValue: content.hash)

        repository.save(id: id, content: content, updateAt: 1)

        #expect(repository.fetchContent(id: id) == content)

        let assetIDs = try database.read { database in
            try PasteboardHistoryAsset.where { $0.pasteboardHistoryID.eq(id) }
                .order(by: \.index)
                .select(\.id)
                .fetchAll(database)
        }
        #expect(assetIDs.map(\.rawValue) == ["\(id.rawValue)_0", "\(id.rawValue)_1", "\(id.rawValue)_2"])
    }

    @Test
    func fetchHistoryDetailsOrdersAndLimitsHistories() throws {
        let content = try #require(PasteboardContent("First"))
        let content2 = try #require(PasteboardContent("Second"))
        let content3 = try #require(PasteboardContent("Third"))
        let id = PasteboardHistory.ID(rawValue: content.hash)
        let id2 = PasteboardHistory.ID(rawValue: content2.hash)
        let id3 = PasteboardHistory.ID(rawValue: content3.hash)

        repository.save(id: id, content: content, updateAt: 1)
        repository.save(id: id2, content: content2, updateAt: 2)
        repository.save(id: id3, content: content3, updateAt: 3)

        #expect(
            repository
                .fetchHistoryDetails(sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 2)
                .map(\.history.id) == [id3, id2]
        )
        #expect(
            repository
                .fetchHistoryDetails(sortsByCreatedAt: true, includesThumbnailAsset: false, limit: 2)
                .map(\.history.id) == [id3, id2]
        )
        repository.save(id: id, content: content, updateAt: 4)

        #expect(
            repository
                .fetchHistoryDetails(sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 2)
                .map(\.history.id) == [id, id3]
        )
        #expect(
            repository
                .fetchHistoryDetails(sortsByCreatedAt: true, includesThumbnailAsset: false, limit: 2)
                .map(\.history.id) == [id3, id2]
        )
    }

    @Test
    func fetchTextsUsesMenuOrderAndTheFirstPreferredTextAsset() throws {
        let fullText = String(repeating: "a", count: 10_001)
        let mixed = try #require(PasteboardContent(assets: [
            .init(type: .URL, data: Data("https://example.org/ignored".utf8)),
            .init(type: .string, data: Data(fullText.utf8)),
            .init(type: .string, data: Data("Ignored".utf8))
        ]))
        let link = try #require(PasteboardContent(assets: [
            .init(type: .URL, data: Data("https://example.org".utf8))
        ]))
        let latest = try #require(PasteboardContent("Latest"))
        let id = PasteboardHistory.ID(rawValue: "A")
        repository.save(id: id, content: mixed, updateAt: 1)
        repository.save(id: .init(rawValue: "B"), content: link, updateAt: 2)
        repository.save(id: .init(rawValue: "C"), content: latest, updateAt: 3)
        repository.save(id: id, content: mixed, updateAt: 4)

        let indices = IndexSet(integersIn: 1...2)
        let byCreation = try #require(repository.fetchTexts(at: indices, sortsByCreatedAt: true, maximumBytes: .max))
        let byUpdate = try #require(repository.fetchTexts(at: indices, sortsByCreatedAt: false, maximumBytes: .max))
        #expect(byCreation.texts == ["https://example.org", fullText])
        #expect(byUpdate.texts == ["Latest", "https://example.org"])
        #expect(repository.fetchTexts(at: IndexSet(integersIn: 2...3), sortsByCreatedAt: false, maximumBytes: .max) == nil)
    }

    @Test
    func fetchTextsLimitsTheCombinedBytesOfSelectedTextAssets() throws {
        let first = try #require(PasteboardContent(assets: [
            .init(type: .string, data: Data("€".utf8)),
            .init(type: .string, data: Data("Ignored".utf8))
        ]))
        let second = try #require(PasteboardContent("Skipped"))
        let third = try #require(PasteboardContent("a"))
        for (time, content) in [first, second, third].enumerated() {
            repository.save(id: .init(rawValue: content.hash), content: content, updateAt: time)
        }

        let indices = IndexSet([0, 2])
        let exact = try #require(repository.fetchTexts(at: indices, sortsByCreatedAt: false, maximumBytes: 4))
        #expect(exact.texts == ["a", "€"])
        #expect(exact.byteCount == 4)
        #expect(repository.fetchTexts(at: indices, sortsByCreatedAt: false, maximumBytes: 3) == nil)
    }

    @Test
    func fetchTextsPropagatesConcealmentFromRequestedItems() throws {
        let oldest = try #require(PasteboardContent("Oldest"))
        let hidden = try #require(PasteboardContent(assets: [
            .init(type: .string, data: Data("Hidden".utf8)),
            .init(type: .concealed, data: Data())
        ]))
        let newest = try #require(PasteboardContent("Newest"))
        for (time, content) in [oldest, hidden, newest].enumerated() {
            repository.save(id: .init(rawValue: content.hash), content: content, updateAt: time)
        }

        let ordinary = try #require(repository.fetchTexts(at: IndexSet([0, 2]), sortsByCreatedAt: false, maximumBytes: .max))
        #expect(ordinary.texts == ["Newest", "Oldest"])
        #expect(!ordinary.isConcealed)

        let mixed = try #require(repository.fetchTexts(at: IndexSet(integersIn: 0...2), sortsByCreatedAt: false, maximumBytes: .max))
        #expect(mixed.texts == ["Newest", "Hidden", "Oldest"])
        #expect(mixed.isConcealed)
    }

    @Test
    func fetchAllTextsSkipsHistoriesWithoutText() throws {
        #expect(repository.fetchAllTexts(sortsByCreatedAt: false) == [])

        let old = try #require(PasteboardContent("Old"))
        let new = try #require(PasteboardContent("New"))
        let image = try #require(PasteboardContent(assets: [.init(type: .tiff, data: Data([0x00]))]))
        let oldID = PasteboardHistory.ID(rawValue: old.hash)
        repository.save(id: oldID, content: old, updateAt: 1)
        repository.save(id: .init(rawValue: image.hash), content: image, updateAt: 2)
        repository.save(id: .init(rawValue: new.hash), content: new, updateAt: 3)
        repository.save(id: oldID, content: old, updateAt: 4)

        #expect(repository.fetchAllTexts(sortsByCreatedAt: true) == ["New", "Old"])
        #expect(repository.fetchAllTexts(sortsByCreatedAt: false) == ["Old", "New"])
    }

    @Test
    func importHistoriesKeepsFileOrderAndSkipsBlankAndRepeatedTexts() throws {
        try repository.importHistories(["First", "  \n", "Second", "First"])

        let histories = repository
            .fetchHistoryDetails(sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 10)
            .map(\.history)
        #expect(histories.map(\.title) == ["First", "Second"])
        #expect(histories.map(\.updateAt) == [1_000_000, 999_998])
        #expect(histories.map(\.id.rawValue) == histories.map(\.contentHash))
        #expect(repository.fetchContent(id: histories[0].id) == PasteboardContent("First"))
    }

    @Test
    func importHistoriesReusesExistingHistory() throws {
        let content = try #require(PasteboardContent("Existing"))
        let id = PasteboardHistory.ID(rawValue: "existing")
        repository.save(id: id, content: content, updateAt: 1)

        try repository.importHistories(["New", "Existing"])

        let histories = repository
            .fetchHistoryDetails(sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 10)
            .map(\.history)
        #expect(histories.map(\.title) == ["New", "Existing"])
        #expect(histories.last?.id == id)
        #expect(histories.last?.createdAt == 1)
        #expect(histories.last?.updateAt == 999_999)
    }

    @Test
    func importHistoriesRollsBackAndThrowsOnDatabaseError() throws {
        @Dependency(\.defaultDatabase) var database
        try database.write { database in
            try database.execute(sql: """
                CREATE TRIGGER "fail_import" BEFORE INSERT ON "pasteboardHistories"
                WHEN NEW."title" = 'Fail' BEGIN SELECT RAISE(ABORT, 'failed'); END
                """)
        }

        #expect(throws: (any Error).self) { try repository.importHistories(["First", "Fail"]) }
        #expect(repository.fetchHistoryDetails(sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 10).isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func importHistoriesNotifiesObserversOnce() async throws {
        var counts = [Int]()
        let cancellable = repository.observeHistories().sink { counts.append($0.count) }
        defer { _ = cancellable }
        try await waitUntil { !counts.isEmpty }

        try repository.importHistories((1...50).map { "Item \($0)" })
        try await waitUntil { counts.last == 50 }

        #expect(counts == [0, 50])
    }

    @Test
    func fetchHistoryDetailsIncludesThumbnailAssetsOnlyWhenRequested() throws {
        let textContent = try #require(PasteboardContent("Hello"))
        let colorContent = try #require(PasteboardContent("#ff0000"))
        let imageContent = try #require(
            PasteboardContent(image: NSImage.create(with: .blue, size: NSSize(width: 20, height: 20)))
        )
        let textID = PasteboardHistory.ID(rawValue: textContent.hash)
        let colorID = PasteboardHistory.ID(rawValue: colorContent.hash)
        let imageID = PasteboardHistory.ID(rawValue: imageContent.hash)

        repository.save(id: textID, content: textContent, updateAt: 1)
        repository.save(id: colorID, content: colorContent, updateAt: 2)
        repository.save(id: imageID, content: imageContent, updateAt: 3)

        let details = repository.fetchHistoryDetails(
            sortsByCreatedAt: false,
            includesThumbnailAsset: true,
            limit: 10
        )
        #expect(details.map(\.history.id) == [imageID, colorID, textID])
        #expect(details[0].thumbnailAsset?.pasteboardHistoryID == imageID)
        #expect(details[0].thumbnailAsset?.kind == .image)
        #expect(details[0].thumbnailAsset?.data.isEmpty == false)
        #expect(details[1].thumbnailAsset?.pasteboardHistoryID == colorID)
        #expect(details[1].thumbnailAsset?.kind == .colorCode)
        #expect(details[1].thumbnailAsset?.data.isEmpty == false)
        #expect(details[2].thumbnailAsset == nil)

        let detailsWithoutThumbnailAssets = repository.fetchHistoryDetails(
            sortsByCreatedAt: false,
            includesThumbnailAsset: false,
            limit: 10
        )
        #expect(detailsWithoutThumbnailAssets.map(\.history.id) == [imageID, colorID, textID])
        #expect(detailsWithoutThumbnailAssets.allSatisfy { $0.thumbnailAsset == nil })
    }

    @Test
    func searchTreatsQueriesAsLiteralSubstrings() throws {
        let content = try #require(PasteboardContent("こんにちは世界 ÄPFEL 100%_ \"AND\""))
        let id = PasteboardHistory.ID(rawValue: content.hash)
        repository.save(id: id, content: content, updateAt: 1)
        let newerContent = try #require(PasteboardContent("Unrelated"))
        repository.save(id: PasteboardHistory.ID(rawValue: newerContent.hash), content: newerContent, updateAt: 2)

        for query in ["  にちは  ", "世界", "ä", "äpfel", "%_", "\"AND\""] {
            let matches = repository.searchHistoryDetails(
                query: query, sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 1
            )
            #expect(matches.map(\.history.id) == [id], "Query: \(query)")
        }

        for query in ["", " \n ", "missing", "\\", "Ä\0PFEL"] {
            let matches = repository.searchHistoryDetails(
                query: query, sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 1
            )
            #expect(matches.isEmpty, "Query: \(query)")
        }
    }

    @Test(arguments: [false, true])
    func searchSortsBeforeLimitingMatches(includesThumbnailAsset: Bool) throws {
        let first = try #require(PasteboardContent("Clipy first"))
        let second = try #require(PasteboardContent("Clipy second"))
        let firstID = PasteboardHistory.ID(rawValue: first.hash)
        let secondID = PasteboardHistory.ID(rawValue: second.hash)
        repository.save(id: firstID, content: first, updateAt: 1)
        repository.save(id: secondID, content: second, updateAt: 2)
        repository.save(id: firstID, content: first, updateAt: 3)

        for (sortsByCreatedAt, expectedID) in [(false, firstID), (true, secondID)] {
            let matches = repository.searchHistoryDetails(
                query: "Clipy", sortsByCreatedAt: sortsByCreatedAt, includesThumbnailAsset: includesThumbnailAsset, limit: 1
            )
            #expect(matches.map(\.history.id) == [expectedID])
        }
    }

    @Test
    func searchMatchesOCRAndIncludesThumbnailsOnRequest() throws {
        let content = try #require(PasteboardContent(image: NSImage.create(with: .blue, size: NSSize(width: 20, height: 20))))
        let id = PasteboardHistory.ID(rawValue: content.hash)
        repository.save(id: id, content: content, updateAt: 1)
        repository.updateOCRText(id: id, ocrText: "Test screenshot with 短文")

        let matches = repository.searchHistoryDetails(
            query: "screenshot", sortsByCreatedAt: false, includesThumbnailAsset: true, limit: 1
        )
        #expect(matches.map(\.history.id) == [id])
        #expect(matches.first?.thumbnailAsset?.kind == .image)

        let matchesWithoutThumbnails = repository.searchHistoryDetails(
            query: "短文", sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 1
        )
        #expect(matchesWithoutThumbnails.map(\.history.id) == [id])
        #expect(matchesWithoutThumbnails.first?.thumbnailAsset == nil)
    }

    @Test
    func searchMatchesCanonicalUnicodeAndCaseVariants() throws {
        let content = try #require(PasteboardContent("ας 12 か\u{3099}きく"))
        let id = PasteboardHistory.ID(rawValue: content.hash)
        repository.save(id: id, content: content, updateAt: 1)
        repository.updateOCRText(id: id, ocrText: "は\u{309A}ひふ")

        for query in ["Σ", "σ", "ς", "σ 1", "が", "がきく", "か\u{3099}きく", "ぱ", "ぱひふ"] {
            let matches = repository.searchHistoryDetails(
                query: query, sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 1
            )
            #expect(matches.map(\.history.id) == [id], "Query: \(query)")
        }
        for query in ["か", "かきく", "は", "はひふ"] {
            let matches = repository.searchHistoryDetails(
                query: query, sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 1
            )
            #expect(matches.isEmpty, "Query: \(query)")
        }
    }

    @Test
    func searchRequiresEveryWhitespaceSeparatedTermAcrossTitleAndOCR() throws {
        let content = try #require(PasteboardContent("GitHub account 仕事"))
        let id = PasteboardHistory.ID(rawValue: content.hash)
        repository.save(id: id, content: content, updateAt: 1)
        repository.updateOCRText(id: id, ocrText: "TOKEN 42")
        let partial = try #require(PasteboardContent("GitHub unrelated"))
        repository.save(id: PasteboardHistory.ID(rawValue: partial.hash), content: partial, updateAt: 2)

        for query in ["token github", "  GITHUB\t42\n仕事  ", "仕事　token", "gi 42", "github github token"] {
            let results = repository.searchHistoryDetails(
                query: query, sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 1
            )
            #expect(results.map(\.history.id) == [id], "Query: \(query)")
        }
    }

    @Test
    func updateOCRTextStoresRecognizedText() throws {
        let imageContent = try #require(
            PasteboardContent(image: NSImage.create(with: .blue, size: NSSize(width: 20, height: 20)))
        )
        let id = PasteboardHistory.ID(rawValue: imageContent.hash)
        repository.save(id: id, content: imageContent, updateAt: 1)

        repository.updateOCRText(id: id, ocrText: "recognized text")

        let history = try #require(repository.fetchHistory(id: id))
        #expect(history.ocrText == "recognized text")
    }

    @Test
    func saveExistingHistoryPreservesOCRText() throws {
        let imageContent = try #require(
            PasteboardContent(image: NSImage.create(with: .blue, size: NSSize(width: 20, height: 20)))
        )
        let id = PasteboardHistory.ID(rawValue: imageContent.hash)
        repository.save(id: id, content: imageContent, updateAt: 1)
        repository.updateOCRText(id: id, ocrText: "recognized text")

        repository.save(id: id, content: imageContent, updateAt: 2)

        let history = try #require(repository.fetchHistory(id: id))
        #expect(history.updateAt == 2)
        #expect(history.ocrText == "recognized text")
    }

    @Test(arguments: ["source-mac", nil])
    func savingExistingHistoryUpdatesTimestampAndFillsMissingDeviceID(originalDeviceID: String?) throws {
        let content = try #require(PasteboardContent("Same"))
        let id = PasteboardHistory.ID(rawValue: content.hash)

        withDependencies {
            $0.deviceIdentifier = originalDeviceID
        } operation: {
            PasteboardHistoryRepository().save(id: id, content: content, updateAt: 1)
        }
        withDependencies {
            $0.deviceIdentifier = "another-mac"
        } operation: {
            PasteboardHistoryRepository().save(id: id, content: content, updateAt: 2)
        }

        #expect(
            repository.fetchHistory(id: id) == PasteboardHistory(
                id: id,
                contentHash: content.hash,
                title: "Same",
                ocrText: nil,
                pasteboardTypes: [.string],
                createdAt: 1,
                updateAt: 2,
                deviceID: originalDeviceID ?? "another-mac"
            )
        )
        #expect(
            repository.fetchHistoryDetails(sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 10).map(\.history.id) == [id]
        )
    }

    @Test
    func deleteHistory() throws {
        let content = try #require(PasteboardContent("Hello"))
        let id = PasteboardHistory.ID(rawValue: content.hash)

        repository.save(id: id, content: content, updateAt: 1)
        #expect(repository.fetchHistory(id: id) != nil)

        repository.deleteHistory(id: id)
        #expect(repository.fetchHistory(id: id) == nil)
    }

    @Test
    func deleteAll() throws {
        let content = try #require(PasteboardContent("First"))
        let content2 = try #require(PasteboardContent("Second"))
        let id = PasteboardHistory.ID(rawValue: content.hash)
        let id2 = PasteboardHistory.ID(rawValue: content2.hash)

        repository.save(id: id, content: content, updateAt: 1)
        repository.save(id: id2, content: content2, updateAt: 2)
        #expect(repository.fetchHistoryDetails(sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 10).count == 2)

        repository.deleteAll()

        #expect(repository.fetchHistoryDetails(sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 10).isEmpty)
    }

    @Test
    func deleteOverflowingHistoriesUsesSelectedSortOrder() throws {
        let content = try #require(PasteboardContent("First"))
        let content2 = try #require(PasteboardContent("Second"))
        let content3 = try #require(PasteboardContent("Third"))
        let id = PasteboardHistory.ID(rawValue: content.hash)
        let id2 = PasteboardHistory.ID(rawValue: content2.hash)
        let id3 = PasteboardHistory.ID(rawValue: content3.hash)

        repository.save(id: id, content: content, updateAt: 1)
        repository.save(id: id2, content: content2, updateAt: 2)
        repository.save(id: id3, content: content3, updateAt: 3)
        repository.save(id: id, content: content, updateAt: 4)

        repository.deleteOverflowingHistories(sortsByCreatedAt: false, maxHistorySize: 2)
        #expect(
            repository
                .fetchHistoryDetails(sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 10)
                .map(\.history.id) == [id, id3]
        )
        #expect(repository.fetchHistory(id: id2) == nil)

        repository.deleteAll()
        repository.save(id: id, content: content, updateAt: 1)
        repository.save(id: id2, content: content2, updateAt: 2)
        repository.save(id: id3, content: content3, updateAt: 3)
        repository.save(id: id, content: content, updateAt: 4)

        repository.deleteOverflowingHistories(sortsByCreatedAt: true, maxHistorySize: 2)
        #expect(
            repository
                .fetchHistoryDetails(sortsByCreatedAt: true, includesThumbnailAsset: false, limit: 10)
                .map(\.history.id) == [id3, id2]
        )
        #expect(repository.fetchHistory(id: id) == nil)

        repository.deleteOverflowingHistories(sortsByCreatedAt: true, maxHistorySize: 0)
        #expect(repository.fetchHistoryDetails(sortsByCreatedAt: true, includesThumbnailAsset: false, limit: 10).isEmpty)
    }
}

private extension PasteboardContent {
    init?(_ string: String) {
        guard let data = string.data(using: .utf8) else {
            return nil
        }
        guard let content = PasteboardContent(assets: [PasteboardContent.Asset(type: .string, data: data)]) else {
            return nil
        }
        self = content
    }
}

private extension PasteboardHistory {
    init(id: PasteboardHistory.ID, contentHash: String, title: String, updateAt: Int) {
        @Dependency(\.deviceIdentifier) var deviceIdentifier

        self.init(
            id: id,
            contentHash: contentHash,
            title: title,
            ocrText: nil,
            pasteboardTypes: [.string],
            createdAt: updateAt,
            updateAt: updateAt,
            deviceID: deviceIdentifier
        )
    }
}
