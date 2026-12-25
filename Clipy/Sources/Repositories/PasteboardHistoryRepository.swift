//
//  PasteboardHistoryRepository.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/05/28.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import Combine
import Dependencies
import SQLiteData

protocol PasteboardHistoryRepositoryProtocol {
    func observeHistories() -> AnyPublisher<[PasteboardHistory], Never>
    func fetchHistoryDetails(
        sortsByCreatedAt: Bool,
        includesThumbnailAsset: Bool,
        limit: Int,
    ) -> [PasteboardHistoryDetail]
    func searchHistoryDetails(
        query: String,
        sortsByCreatedAt: Bool,
        includesThumbnailAsset: Bool,
        limit: Int
    ) -> [PasteboardHistoryDetail]
    func fetchHistory(id: PasteboardHistory.ID) -> PasteboardHistory?
    func fetchHistoryID(contentHash: String) -> PasteboardHistory.ID?
    func fetchContent(id: PasteboardHistory.ID) -> PasteboardContent?
    func fetchTexts(at indices: IndexSet, sortsByCreatedAt: Bool, maximumBytes: Int) -> PasteboardHistoryTexts?
    /// Fetches the texts of all histories, skipping entries without text.
    func fetchAllTexts(sortsByCreatedAt: Bool) -> [String]?

    func save(id: PasteboardHistory.ID, content: PasteboardContent, updateAt: Int)
    /// Imports texts, ordered from newest to oldest, in a single transaction.
    func importHistories(_ texts: [String]) throws
    func updateOCRText(id: PasteboardHistory.ID, ocrText: String)
    func deleteHistory(id: PasteboardHistory.ID)
    func deleteAll()
    func deleteOverflowingHistories(sortsByCreatedAt: Bool, maxHistorySize: Int)
}

extension PasteboardHistoryRepositoryProtocol {
    func save(id: PasteboardHistory.ID, content: PasteboardContent, at date: Date = .now) {
        save(id: id, content: content, updateAt: Int(date.timeIntervalSince1970))
    }
}

final class PasteboardHistoryRepository: PasteboardHistoryRepositoryProtocol {
    @Dependency(\.defaultDatabase)
    private var database
    @Dependency(\.deviceIdentifier)
    private var deviceIdentifier
    @Dependency(\.date.now)
    private var now

    @FetchAll(PasteboardHistory.all.order { $0.updateAt.desc() })
    private var histories

    func observeHistories() -> AnyPublisher<[PasteboardHistory], Never> {
        _histories.publisher.eraseToAnyPublisher()
    }

    func fetchHistoryDetails(
        sortsByCreatedAt: Bool,
        includesThumbnailAsset: Bool,
        limit: Int
    ) -> [PasteboardHistoryDetail] {
        withErrorReporting {
            try database.read { database in
                let histories = orderedHistories(sortsByCreatedAt: sortsByCreatedAt).limit(limit)

                guard includesThumbnailAsset else {
                    return try histories
                        .fetchAll(database)
                        .map { PasteboardHistoryDetail(history: $0, thumbnailAsset: nil) }
                }

                return try histories
                    .leftJoin(PasteboardHistoryThumbnailAsset.all) { $0.id.eq($1.pasteboardHistoryID) }
                    .select { PasteboardHistoryDetail.Columns(history: $0, thumbnailAsset: $1) }
                    .fetchAll(database)
            }
        } ?? []
    }

    func searchHistoryDetails(
        query: String,
        sortsByCreatedAt: Bool,
        includesThumbnailAsset: Bool,
        limit: Int
    ) -> [PasteboardHistoryDetail] {
        let terms = SQLiteDataDatabase.normalizeSearchText(query).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !terms.isEmpty, !query.utf8.contains(0) else {
            return []
        }

        return withErrorReporting {
            try database.read { database in
                let matches = PasteboardHistorySearch.where { columns in
                    for term in terms {
                        if term.unicodeScalars.count >= 3 {
                            let phrase = "\"\(term.replacingOccurrences(of: "\"", with: "\"\""))\""
                            columns.match(phrase)
                        } else {
                            // Trigram MATCH requires three scalars. Search the same normalized text for shorter terms.
                            columns.title.instr(term) > 0 || columns.ocrText.instr(term) > 0
                        }
                    }
                }
                .join(PasteboardHistory.all) { $0.id.eq($1.id) }
                .order { _, histories in
                    if sortsByCreatedAt {
                        histories.createdAt.desc()
                    } else {
                        histories.updateAt.desc()
                    }
                }
                .limit(limit)

                guard includesThumbnailAsset else {
                    return try matches
                        .select { $1 }
                        .fetchAll(database)
                        .map { PasteboardHistoryDetail(history: $0, thumbnailAsset: nil) }
                }

                return try matches
                    .leftJoin(PasteboardHistoryThumbnailAsset.all) { $1.id.eq($2.pasteboardHistoryID) }
                    .select { PasteboardHistoryDetail.Columns(history: $1, thumbnailAsset: $2) }
                    .fetchAll(database)
            }
        } ?? []
    }

    func fetchHistory(id: PasteboardHistory.ID) -> PasteboardHistory? {
        withErrorReporting {
            try database.read { database in
                try PasteboardHistory.find(id).fetchOne(database)
            }
        }
    }

    func fetchHistoryID(contentHash: String) -> PasteboardHistory.ID? {
        withErrorReporting {
            try database.read { database in
                try fetchHistoryID(contentHash: contentHash, in: database)
            }
        }
    }

    func fetchContent(id: PasteboardHistory.ID) -> PasteboardContent? {
        withErrorReporting {
            try database.read { database in
                let assets = try PasteboardHistoryAsset
                    .where { $0.pasteboardHistoryID.eq(id) }
                    .order(by: \.index)
                    .fetchAll(database)
                return PasteboardContent(
                    assets: assets.map {
                        PasteboardContent.Asset(type: $0.pasteboardType, data: $0.data)
                    }
                )
            }
        }
    }

    func fetchTexts(at indices: IndexSet, sortsByCreatedAt: Bool, maximumBytes: Int) -> PasteboardHistoryTexts? {
        guard let first = indices.first, let last = indices.last else {
            return PasteboardHistoryTexts(texts: [], isConcealed: false, byteCount: 0)
        }
        let count = last - first + 1
        return withErrorReporting {
            try database.read { database in
                let histories = try orderedHistories(sortsByCreatedAt: sortsByCreatedAt)
                    .limit(count)
                    .offset(first)
                    .select { ($0.id, $0.pasteboardTypes) }
                    .fetchAll(database)
                guard histories.count == count else { return nil }

                var assetIDs: [PasteboardHistoryAsset.ID] = []
                var isConcealed = false
                for index in indices {
                    let (historyID, types) = histories[index - first]
                    guard let assetID = textAssetID(for: historyID, types: types) else { return nil }
                    assetIDs.append(assetID)
                    if types.contains(.concealed) { isConcealed = true }
                }

                let byteCount = try PasteboardHistoryAsset
                    .where { $0.id.in(assetIDs) }
                    .select { $0.data.length().sum() ?? 0 }
                    .fetchOne(database)
                guard let byteCount, byteCount <= maximumBytes else { return nil }

                let textsByID = try fetchTexts(assetIDs: assetIDs, in: database)
                let texts = assetIDs.compactMap { textsByID[$0] }
                guard texts.count == assetIDs.count else { return nil }
                return PasteboardHistoryTexts(texts: texts, isConcealed: isConcealed, byteCount: byteCount)
            }
        }
    }

    func fetchAllTexts(sortsByCreatedAt: Bool) -> [String]? {
        withErrorReporting {
            try database.read { database in
                let assetIDs = try orderedHistories(sortsByCreatedAt: sortsByCreatedAt)
                    .select { ($0.id, $0.pasteboardTypes) }
                    .fetchAll(database)
                    .compactMap { textAssetID(for: $0, types: $1) }
                let textsByID = try fetchTexts(assetIDs: assetIDs, in: database)
                return assetIDs.compactMap { textsByID[$0] }
            }
        }
    }

    func save(id: PasteboardHistory.ID, content: PasteboardContent, updateAt: Int) {
        withErrorReporting {
            try database.write { database in
                try save(id: id, content: content, updateAt: updateAt, in: database)
            }
        }
    }

    func importHistories(_ texts: [String]) throws {
        let timestamp = Int(now.timeIntervalSince1970)
        try database.write { database in
            var importedHashes = Set<String>()
            for (index, text) in texts.enumerated() {
                let asset = PasteboardContent.Asset(type: .string, data: Data(text.utf8))
                guard let content = PasteboardContent(assets: [asset]), !content.isBlankText else { continue }
                // Keep the timestamp of the first occurrence when the file contains duplicates.
                guard importedHashes.insert(content.hash).inserted else { continue }

                let existingID = try fetchHistoryID(contentHash: content.hash, in: database)
                let id = existingID ?? PasteboardHistory.ID(rawValue: content.hash)
                try save(id: id, content: content, updateAt: timestamp - index, in: database)
            }
        }
    }

    func updateOCRText(id: PasteboardHistory.ID, ocrText: String) {
        withErrorReporting {
            try database.write { database in
                try PasteboardHistory
                    .find(id)
                    .update { $0.ocrText = #bind(ocrText) }
                    .execute(database)
            }
        }
    }

    func deleteHistory(id: PasteboardHistory.ID) {
        withErrorReporting {
            try database.write { database in
                try PasteboardHistory
                    .delete()
                    .where { $0.id.eq(id) }
                    .execute(database)
            }
        }
    }

    func deleteAll() {
        withErrorReporting {
            try database.write { database in
                try PasteboardHistory.delete().execute(database)
            }
        }
    }

    func deleteOverflowingHistories(sortsByCreatedAt: Bool, maxHistorySize: Int) {
        guard maxHistorySize > 0 else {
            deleteAll()
            return
        }
        withErrorReporting {
            try database.write { database in
                let deletingIDs = try orderedHistories(sortsByCreatedAt: sortsByCreatedAt)
                    .limit(-1)
                    .offset(maxHistorySize)
                    .select { $0.id }
                    .fetchAll(database)
                guard !deletingIDs.isEmpty else { return }
                try PasteboardHistory
                    .delete()
                    .where { $0.id.in(deletingIDs) }
                    .execute(database)
            }
        }
    }
}

private extension PasteboardHistoryRepository {
    func orderedHistories(sortsByCreatedAt: Bool) -> SelectOf<PasteboardHistory> {
        PasteboardHistory.order { columns in
            if sortsByCreatedAt {
                columns.createdAt.desc()
            } else {
                columns.updateAt.desc()
            }
        }
    }

    func fetchHistoryID(contentHash: String, in database: Database) throws -> PasteboardHistory.ID? {
        try PasteboardHistory
            .where { $0.contentHash.eq(contentHash) }
            .order { $0.updateAt.desc() }
            .select(\.id)
            .limit(1)
            .fetchOne(database)
    }

    func textAssetID(for id: PasteboardHistory.ID, types: [NSPasteboard.PasteboardType]) -> PasteboardHistoryAsset.ID? {
        guard let type = NSPasteboard.preferredTextType(in: types),
              let index = types.firstIndex(of: type) else { return nil }
        return PasteboardHistoryAsset.id(for: id, index: index)
    }

    func fetchTexts(
        assetIDs: [PasteboardHistoryAsset.ID],
        in database: Database
    ) throws -> [PasteboardHistoryAsset.ID: String] {
        let assets = try PasteboardHistoryAsset
            .where { $0.id.in(assetIDs) }
            .select { ($0.id, $0.data) }
            .fetchAll(database)
        return Dictionary(uniqueKeysWithValues: assets).compactMapValues { String(data: $0, encoding: .utf8) }
    }

    func save(id: PasteboardHistory.ID, content: PasteboardContent, updateAt: Int, in database: Database) throws {
        let existingHistory = try PasteboardHistory
            .find(id)
            .fetchOne(database)
        let history = PasteboardHistory(
            id: id,
            contentHash: existingHistory?.contentHash ?? content.hash,
            title: existingHistory?.title ?? content.stringValue.map { String($0.prefix(10000)) } ?? "",
            ocrText: existingHistory?.ocrText,
            pasteboardTypes: existingHistory?.pasteboardTypes ?? content.types,
            createdAt: existingHistory?.createdAt ?? updateAt,
            updateAt: updateAt,
            deviceID: existingHistory?.deviceID ?? deviceIdentifier
        )
        try PasteboardHistory
            .upsert { history }
            .execute(database)
        // Keep the existing assets when reusing a history entry.
        if existingHistory == nil {
            let assets = content.assets.enumerated().map { index, asset in
                PasteboardHistoryAsset(
                    id: PasteboardHistoryAsset.id(for: id, index: index),
                    pasteboardHistoryID: id,
                    index: index,
                    pasteboardType: asset.type,
                    data: asset.data
                )
            }
            try PasteboardHistoryAsset.insert { assets }.execute(database)
            if let thumbnailAsset = thumbnailAsset(from: content, id: id) {
                try PasteboardHistoryThumbnailAsset.insert { thumbnailAsset }.execute(database)
            }
        }
    }

    func thumbnailAsset(from content: PasteboardContent, id: PasteboardHistory.ID) -> PasteboardHistoryThumbnailAsset? {
        var asset: PasteboardHistoryThumbnailAsset?
        if let thumbnailImage = content.thumbnailImage, let thumbnailData = thumbnailImage.tiffRepresentation {
            asset = PasteboardHistoryThumbnailAsset(
                pasteboardHistoryID: id,
                kind: .image,
                data: thumbnailData
            )
        }
        if let colorCodeImage = content.colorCodeImage, let colorCodeData = colorCodeImage.tiffRepresentation {
            asset = PasteboardHistoryThumbnailAsset(
                pasteboardHistoryID: id,
                kind: .colorCode,
                data: colorCodeData
            )
        }
        return asset
    }
}

extension DependencyValues {
    var pasteboardHistoryRepository: PasteboardHistoryRepositoryProtocol {
        get { self[PasteboardHistoryRepositoryKey.self] }
        set { self[PasteboardHistoryRepositoryKey.self] = newValue }
    }

    private enum PasteboardHistoryRepositoryKey: DependencyKey {
        static let liveValue: any PasteboardHistoryRepositoryProtocol = PasteboardHistoryRepository()
    }
}
