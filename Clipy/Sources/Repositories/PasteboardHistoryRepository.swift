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

/// A history to save with `PasteboardHistoryRepositoryProtocol.save(_:)`.
struct PasteboardHistoryInput {
    let id: PasteboardHistory.ID
    let content: PasteboardContent
    let updateAt: Int
}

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

    func save(id: PasteboardHistory.ID, content: PasteboardContent, updateAt: Int)
    /// Saves several histories in one transaction, so observers see a single change.
    func save(_ histories: [PasteboardHistoryInput])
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
                try PasteboardHistory
                    .where { $0.contentHash.eq(contentHash) }
                    .order { $0.updateAt.desc() }
                    .select(\.id)
                    .limit(1)
                    .fetchOne(database)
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
                    guard let type = NSPasteboard.preferredTextType(in: types),
                          let assetIndex = types.firstIndex(of: type) else { return nil }
                    assetIDs.append(PasteboardHistoryAsset.id(for: historyID, index: assetIndex))
                    if types.contains(.concealed) { isConcealed = true }
                }

                let query = PasteboardHistoryAsset.where { $0.id.in(assetIDs) }
                let byteCount = try query
                    .select { $0.data.length().sum() ?? 0 }
                    .fetchOne(database)
                guard let byteCount, byteCount <= maximumBytes else { return nil }

                let assets = try query
                    .select { ($0.id, $0.data) }
                    .fetchAll(database)
                let dataByID = Dictionary(uniqueKeysWithValues: assets)
                var texts: [String] = []
                for id in assetIDs {
                    guard let data = dataByID[id], let text = String(data: data, encoding: .utf8) else { return nil }
                    texts.append(text)
                }
                return PasteboardHistoryTexts(texts: texts, isConcealed: isConcealed, byteCount: byteCount)
            }
        }
    }

    func save(id: PasteboardHistory.ID, content: PasteboardContent, updateAt: Int) {
        save([PasteboardHistoryInput(id: id, content: content, updateAt: updateAt)])
    }

    func save(_ histories: [PasteboardHistoryInput]) {
        guard !histories.isEmpty else { return }
        withErrorReporting {
            try database.write { database in
                for input in histories {
                    try save(input, in: database)
                }
            }
        }
    }

    private func save(_ input: PasteboardHistoryInput, in database: Database) throws {
        let (id, content, updateAt) = (input.id, input.content, input.updateAt)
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
