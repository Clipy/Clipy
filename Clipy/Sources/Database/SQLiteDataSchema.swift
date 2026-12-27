//
//  SQLiteDataSchema.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/05/22.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import SQLiteData
import Tagged

@Table
struct PasteboardHistory: Identifiable, Equatable {
    typealias ID = Tagged<Self, String>

    @Column(primaryKey: true)
    let id: ID
    let contentHash: String
    let title: String
    let ocrText: String?
    @Column(as: [NSPasteboard.PasteboardType].JSONRepresentation.self)
    let pasteboardTypes: [NSPasteboard.PasteboardType]
    let createdAt: Int
    let updateAt: Int
    let deviceID: String?
}

@Table
struct PasteboardHistoryAsset: Identifiable, Equatable {
    typealias ID = Tagged<Self, String>

    @Column(primaryKey: true)
    let id: ID
    let pasteboardHistoryID: PasteboardHistory.ID
    let index: Int
    let pasteboardType: NSPasteboard.PasteboardType
    let data: Data

    static func id(for historyID: PasteboardHistory.ID, index: Int) -> ID {
        ID(rawValue: "\(historyID.rawValue)_\(index)")
    }
}

@Table
struct PasteboardHistoryThumbnailAsset: Identifiable, Equatable {
    @Column(primaryKey: true)
    let pasteboardHistoryID: PasteboardHistory.ID
    let kind: Kind
    let data: Data
    var id: PasteboardHistory.ID { pasteboardHistoryID }

    enum Kind: String, QueryBindable {
        case image
        case colorCode
    }
}

@Selection
struct PasteboardHistoryDetail: Equatable {
    let history: PasteboardHistory
    let thumbnailAsset: PasteboardHistoryThumbnailAsset?
}

@Table
struct PasteboardHistorySearch: FTS5, Equatable {
    let id: PasteboardHistory.ID
    let title: String
    let ocrText: String
}

@Table
struct SnippetFolder: Identifiable, Equatable {
    typealias ID = Tagged<Self, UUID>

    static let defaultTitle = "untitled folder"

    @Column(primaryKey: true)
    let id: ID
    var title: String
    var index: Int
    var isEnabled: Bool
}

@Table
struct SnippetFolderSearch: FTS5, Equatable {
    let id: SnippetFolder.ID
    let title: String
}

@Table
struct Snippet: Identifiable, Equatable {
    typealias ID = Tagged<Self, UUID>

    static let defaultTitle = "untitled snippet"

    @Column(primaryKey: true)
    let id: ID
    var folderID: SnippetFolder.ID
    var title: String
    var content: String
    var index: Int
    var isEnabled: Bool
}

@Table
struct SnippetSearch: FTS5, Equatable {
    let id: Snippet.ID
    let title: String
    let content: String
}

@Selection
struct SnippetSearchResult {
    let folderTitle: String
    let snippet: Snippet
}

extension NSPasteboard.PasteboardType: @retroactive SQLiteType {}
extension NSPasteboard.PasteboardType: @retroactive QueryBindable {}
extension NSPasteboard.PasteboardType: @retroactive Codable {}
