//
//  PasteboardHistoryTransfer.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2026 Clipy Project.
//

import AEXML
import Dependencies
import Foundation
import Sharing

/// Exports and imports text clipboard history as an XML file.
///
/// The file looks like this:
///
/// ```xml
/// <histories>
///     <history createdAt="1765340000" updateAt="1765340000">
///         <content>Copied text</content>
///     </history>
/// </histories>
/// ```
///
/// Histories are written from oldest to newest. The `createdAt` and `updateAt` attributes are optional,
/// so files that contain only `<content>` elements can also be imported. Their histories are treated as
/// older than the existing history and keep the order of the file.
struct PasteboardHistoryTransfer {
    struct Entry: Equatable {
        let content: String
        let createdAt: Int?
        let updateAt: Int?
    }

    enum TransferError: Error, Equatable {
        case invalidDocument
    }

    enum XML {
        static let rootElement = "histories"
        static let historyElement = "history"
        static let contentElement = "content"
        static let createdAtAttribute = "createdAt"
        static let updateAtAttribute = "updateAt"
    }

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
    /// Returns the XML data of all text histories, from oldest to newest.
    /// Histories without text, such as images and files, are skipped.
    func exportData() -> Data {
        let details = pasteboardHistoryRepository.fetchHistoryDetails(
            sortsByCreatedAt: !reordersClipsAfterPasting,
            includesThumbnailAsset: false,
            limit: .max
        )
        let entries = details.reversed().compactMap { detail -> Entry? in
            guard
                let content = pasteboardHistoryRepository.fetchContent(id: detail.history.id),
                !content.isBlankText,
                let string = content.stringValue,
                !string.isEmpty
            else {
                return nil
            }
            return Entry(content: string, createdAt: detail.history.createdAt, updateAt: detail.history.updateAt)
        }
        return Data(Self.makeDocument(entries: entries).xml.utf8)
    }

    // MARK: - Import
    /// Imports histories from XML data and returns the number of imported histories.
    ///
    /// Histories whose content already exists are skipped. After importing, histories over the history limit
    /// are deleted, starting from the oldest.
    @discardableResult
    func importData(_ data: Data) throws -> Int {
        let entries = try Self.parse(data)
        let fallbackBase = Int(now.timeIntervalSince1970) - entries.count

        var histories = [PasteboardHistoryInput]()
        var importedHashes = Set<String>()
        for (index, entry) in entries.enumerated() {
            guard let content = PasteboardContent(string: entry.content), !content.isBlankText else { continue }
            guard !importedHashes.contains(content.hash),
                  pasteboardHistoryRepository.fetchHistoryID(contentHash: content.hash) == nil else { continue }

            // The repository stores one timestamp for new histories, so use the one that matches the sort order.
            let timestamp = reordersClipsAfterPasting
                ? entry.updateAt ?? entry.createdAt
                : entry.createdAt ?? entry.updateAt
            histories.append(PasteboardHistoryInput(
                id: PasteboardHistory.ID(rawValue: uuid().uuidString),
                content: content,
                updateAt: timestamp ?? fallbackBase + index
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

// MARK: - XML
extension PasteboardHistoryTransfer {
    static func makeDocument(entries: [Entry]) -> AEXMLDocument {
        let document = AEXMLDocument()
        let rootElement = document.addChild(name: XML.rootElement)
        entries.forEach { entry in
            var attributes = [String: String]()
            attributes[XML.createdAtAttribute] = entry.createdAt.map(String.init)
            attributes[XML.updateAtAttribute] = entry.updateAt.map(String.init)
            let historyElement = rootElement.addChild(name: XML.historyElement, attributes: attributes)
            historyElement.addChild(name: XML.contentElement, value: entry.content)
        }
        return document
    }

    static func parse(_ data: Data) throws -> [Entry] {
        var options = AEXMLOptions()
        options.parserSettings.shouldTrimWhitespace = false
        let document: AEXMLDocument
        do {
            document = try AEXMLDocument(xml: data, options: options)
        } catch {
            throw TransferError.invalidDocument
        }
        guard document.root.name == XML.rootElement else {
            throw TransferError.invalidDocument
        }
        return document.root.children
            .filter { $0.name == XML.historyElement }
            .compactMap { element in
                guard let content = element[XML.contentElement].value, !content.isEmpty else { return nil }
                return Entry(
                    content: content,
                    createdAt: element.attributes[XML.createdAtAttribute].flatMap(Int.init),
                    updateAt: element.attributes[XML.updateAtAttribute].flatMap(Int.init)
                )
            }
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
