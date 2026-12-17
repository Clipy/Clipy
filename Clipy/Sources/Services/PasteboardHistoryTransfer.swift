//
//  PasteboardHistoryTransfer.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2026 Clipy Project.
//

import Dependencies
import Foundation
import Sharing

/// Exports and imports text clipboard history with `PasteboardHistoryXMLFile`.
struct PasteboardHistoryTransfer {
    @Dependency(\.pasteboardHistoryRepository)
    private var pasteboardHistoryRepository
    @Dependency(\.date.now)
    private var now
    @Dependency(\.uuid)
    private var uuid

    @Shared(.maximumHistoryCount)
    private var maximumHistoryCount
    @Shared(.reordersClipsAfterPasting)
    private var reordersClipsAfterPasting

    // MARK: - Export
    /// Returns a file of all text histories, from newest to oldest as in the history menu.
    /// Histories without text, such as images and files, are skipped.
    func makeExportFile() -> PasteboardHistoryXMLFile {
        let details = pasteboardHistoryRepository.fetchHistoryDetails(
            sortsByCreatedAt: !reordersClipsAfterPasting,
            includesThumbnailAsset: false,
            limit: .max
        )
        let contents = details.compactMap { detail -> String? in
            guard
                let content = pasteboardHistoryRepository.fetchContent(id: detail.history.id),
                !content.isBlankText,
                let string = content.stringValue,
                !string.isEmpty
            else {
                return nil
            }
            return string
        }
        return PasteboardHistoryXMLFile(contents: contents)
    }

    // MARK: - Import
    /// Imports histories from a file and returns the number of imported histories.
    ///
    /// The first history in the file gets the current time and each following history one second less,
    /// so imported histories keep the order of the file. Histories whose content already exists are skipped.
    /// After importing, histories over the history limit are deleted, starting from the oldest.
    @discardableResult
    func importHistories(from file: PasteboardHistoryXMLFile) -> Int {
        let timestamp = Int(now.timeIntervalSince1970)

        var histories = [PasteboardHistoryInput]()
        var importedHashes = Set<String>()
        for (index, string) in file.contents.enumerated() {
            guard let content = PasteboardContent(string: string), !content.isBlankText else { continue }
            guard !importedHashes.contains(content.hash),
                  pasteboardHistoryRepository.fetchHistoryID(contentHash: content.hash) == nil else { continue }

            histories.append(PasteboardHistoryInput(
                id: PasteboardHistory.ID(rawValue: uuid().uuidString),
                content: content,
                updateAt: timestamp - index
            ))
            importedHashes.insert(content.hash)
        }
        // Save in one transaction. Saving one by one makes observers, such as the menu, rebuild for every history.
        pasteboardHistoryRepository.save(histories)

        pasteboardHistoryRepository.deleteOverflowingHistories(
            sortsByCreatedAt: !reordersClipsAfterPasting,
            maxHistorySize: maximumHistoryCount
        )
        return histories.count
    }
}

// MARK: - PasteboardContent
extension PasteboardContent {
    init?(string: String) {
        self.init(assets: [Asset(type: .string, data: Data(string.utf8))])
    }
}

extension DependencyValues {
    var pasteboardHistoryTransfer: PasteboardHistoryTransfer {
        get { self[PasteboardHistoryTransferKey.self] }
        set { self[PasteboardHistoryTransferKey.self] = newValue }
    }

    private enum PasteboardHistoryTransferKey: DependencyKey {
        static var liveValue: PasteboardHistoryTransfer { PasteboardHistoryTransfer() }
    }
}
