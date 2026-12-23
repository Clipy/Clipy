// 
//  SnippetRepository.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
// 
//  Created by Shunsuke Furubayashi on 2026/05/23.
// 
//  Copyright © 2015-2026 Clipy Project.
//

import Combine
import Dependencies
import SQLiteData

protocol SnippetRepositoryProtocol {
    func observeFolderDetails() -> AnyPublisher<[SnippetFolderDetail], Never>
    func fetchFolderDetails() -> [SnippetFolderDetail]
    func fetchFolderDetail(id: SnippetFolder.ID) -> SnippetFolderDetail?

    func searchSnippets(query: String, folderID: SnippetFolder.ID?, limit: Int) -> [SnippetSearchResult]

    func insertFolder() -> SnippetFolder?
    func insertFolders(_ folders: [SnippetsXMLFile.XMLFolder]) -> [SnippetFolderDetail]?
    func updateFolderTitle(_ id: SnippetFolder.ID, title: String)
    func updateFolderIsEnabled(_ id: SnippetFolder.ID, isEnabled: Bool)
    func updateFolderIndexes(_ folderIDs: [SnippetFolder.ID])
    func deleteFolder(_ id: SnippetFolder.ID)

    func fetchSnippet(id: Snippet.ID) -> Snippet?
    func insertSnippet(to id: SnippetFolder.ID) -> Snippet?
    func duplicateSnippet(_ id: Snippet.ID) -> Snippet?
    func updateSnippetTitle(_ id: Snippet.ID, title: String)
    func updateSnippetContent(_ id: Snippet.ID, content: String)
    func updateSnippetIsEnabled(_ id: Snippet.ID, isEnabled: Bool)
    func updateSnippetIndexes(_ snippetIDs: [Snippet.ID])
    func moveSnippet(_ id: Snippet.ID, to folderID: SnippetFolder.ID, snippetIDs: [Snippet.ID])
    func deleteSnippet(_ id: Snippet.ID)
}

final class SnippetRepository: SnippetRepositoryProtocol {
    @Dependency(\.defaultDatabase)
    private var database

    @FetchAll(SnippetFolder.all.order(by: \.index))
    private var folders
    @FetchAll(Snippet.all.order(by: \.index))
    private var snippets

    func observeFolderDetails() -> AnyPublisher<[SnippetFolderDetail], Never> {
        Publishers.CombineLatest(_folders.publisher, _snippets.publisher)
            .map { Self.folderDetails(folders: $0, snippets: $1) }
            .eraseToAnyPublisher()
    }

    func fetchFolderDetails() -> [SnippetFolderDetail] {
        withErrorReporting {
            try database.read { database in
                let folders = try SnippetFolder.all.order(by: \.index)
                    .fetchAll(database)
                let snippets = try Snippet.all.order(by: \.index)
                    .fetchAll(database)
                return Self.folderDetails(folders: folders, snippets: snippets)
            }
        } ?? []
    }

    func fetchFolderDetail(id: SnippetFolder.ID) -> SnippetFolderDetail? {
        withErrorReporting {
            try database.read { database in
                guard let folder = try SnippetFolder.find(id).fetchOne(database) else {
                    return nil
                }
                let snippets = try Snippet.where { $0.folderID.eq(id) }.order(by: \.index).fetchAll(database)
                return SnippetFolderDetail(folder: folder, snippets: snippets)
            }
        }
    }

    func searchSnippets(query: String, folderID: SnippetFolder.ID?, limit: Int) -> [SnippetSearchResult] {
        let terms = SQLiteDataDatabase.normalizeSearchText(query).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !terms.isEmpty, !query.utf8.contains(0) else {
            return []
        }

        return withErrorReporting {
            try database.read { database in
                let matches = terms.map { term in
                    let searchIDs = SnippetSearch.where { columns in
                        if term.unicodeScalars.count >= 3 {
                            let phrase = "\"\(term.replacingOccurrences(of: "\"", with: "\"\""))\""
                            columns.match(phrase)
                        } else {
                            columns.title.instr(term) > 0 || columns.content.instr(term) > 0
                        }
                    }
                    .select(\.id)
                    let folderIDs = SnippetFolderSearch.where { columns in
                        if term.unicodeScalars.count >= 3 {
                            let phrase = "\"\(term.replacingOccurrences(of: "\"", with: "\"\""))\""
                            columns.match(phrase)
                        } else {
                            columns.title.instr(term) > 0
                        }
                    }
                    .select(\.id)
                    return (searchIDs: searchIDs, folderIDs: folderIDs)
                }
                let directMatches = matches.reduce(Snippet.none) { snippets, match in
                    snippets.or(Snippet.where { $0.id.in(match.searchIDs) })
                }
                .select(\.id)

                var snippets = Snippet
                    .where(\.isEnabled)
                    .where { columns in
                        for match in matches {
                            columns.id.in(match.searchIDs) || columns.folderID.in(match.folderIDs)
                        }
                    }
                if let folderID {
                    snippets = snippets
                        .where { $0.folderID.eq(folderID) }
                }

                return try snippets
                    .join(SnippetFolder.where(\.isEnabled)) { $0.folderID.eq($1.id) }
                    .order { ($0.id.in(directMatches).desc(), $1.index, $0.index) }
                    .limit(limit)
                    .select { SnippetSearchResult.Columns(folderTitle: $1.title, snippet: $0) }
                    .fetchAll(database)
            }
        } ?? []
    }

    func insertFolder() -> SnippetFolder? {
        withErrorReporting {
            return try database.write { database in
                let lastIndex = try SnippetFolder.order { $0.index.desc() }
                    .select { $0.index }
                    .fetchOne(database) ?? -1
                let folder = SnippetFolder.Draft(
                    title: SnippetFolder.defaultTitle,
                    index: lastIndex + 1,
                    isEnabled: true
                )
                return try SnippetFolder.insert { folder }.returning(\.self).fetchOne(database)
            }
        }
    }

    func insertFolders(_ folders: [SnippetsXMLFile.XMLFolder]) -> [SnippetFolderDetail]? {
        withErrorReporting {
            try database.write { database in
                let lastIndex = try SnippetFolder.order { $0.index.desc() }
                    .select { $0.index }
                    .fetchOne(database) ?? -1
                var details = [SnippetFolderDetail]()
                try folders.enumerated().forEach { index, folder in
                    let draft = SnippetFolder.Draft(
                        title: folder.title,
                        index: lastIndex + index + 1,
                        isEnabled: true
                    )
                    guard let insertedFolder = try SnippetFolder.insert(values: { draft }).returning(\.self).fetchOne(database) else {
                        return
                    }
                    let snippets = folder.snippets.enumerated().map { snippetIndex, snippet in
                        Snippet.Draft(
                            folderID: insertedFolder.id,
                            title: snippet.title,
                            content: snippet.content,
                            index: snippetIndex,
                            isEnabled: true
                        )
                    }
                    let insertedSnippets = try Snippet.insert { snippets }.returning(\.self).fetchAll(database)
                    details.append(SnippetFolderDetail(folder: insertedFolder, snippets: insertedSnippets))
                }
                return details
            }
        }
    }

    func updateFolderTitle(_ id: SnippetFolder.ID, title: String) {
        withErrorReporting {
            try database.write { database in
                try SnippetFolder.where { $0.id.eq(id) }
                    .update { $0.title = title }
                    .execute(database)
            }
        }
    }

    func updateFolderIsEnabled(_ id: SnippetFolder.ID, isEnabled: Bool) {
        withErrorReporting {
            try database.write { database in
                try SnippetFolder.where { $0.id.eq(id) }
                    .update { $0.isEnabled = isEnabled }
                    .execute(database)
            }
        }
    }

    func updateFolderIndexes(_ folderIDs: [SnippetFolder.ID]) {
        withErrorReporting {
            try database.write { database in
                try folderIDs.enumerated().forEach { index, folderID in
                    try SnippetFolder.where { $0.id.eq(folderID) }
                        .update { $0.index = index }
                        .execute(database)
                }
            }
        }
    }

    func deleteFolder(_ id: SnippetFolder.ID) {
        withErrorReporting {
            try database.write { database in
                try SnippetFolder.delete().where { $0.id.eq(id) }.execute(database)
            }
        }
    }

    func fetchSnippet(id: Snippet.ID) -> Snippet? {
        withErrorReporting {
            try database.read { database in
                try Snippet.find(id).fetchOne(database)
            }
        }
    }

    func insertSnippet(to id: SnippetFolder.ID) -> Snippet? {
        withErrorReporting {
            return try database.write { database in
                let lastIndex = try Snippet.where { $0.folderID.eq(id) }
                    .order { $0.index.desc() }
                    .select { $0.index }
                    .fetchOne(database) ?? -1
                let snippet = Snippet.Draft(
                    folderID: id,
                    title: Snippet.defaultTitle,
                    content: "",
                    index: lastIndex + 1,
                    isEnabled: true
                )
                // On macOS 13, fetchOne caused snippet insertion to fail with "Transaction was aborted".
                // Use fetchAll to consume the RETURNING result completely before committing.
                // https://github.com/Clipy/Clipy/issues/660
                return try Snippet.insert { snippet }.returning(\.self).fetchAll(database).first
            }
        }
    }

    func duplicateSnippet(_ id: Snippet.ID) -> Snippet? {
        withErrorReporting {
            try database.write { database in
                guard let source = try Snippet.find(id).fetchOne(database) else { return nil }
                let siblings = try Snippet.where { $0.folderID.eq(source.folderID) }
                    .order(by: \.index)
                    .fetchAll(database)
                guard let position = siblings.firstIndex(where: { $0.id == id }) else { return nil }
                let draft = Snippet.Draft(
                    folderID: source.folderID,
                    title: source.title,
                    content: source.content,
                    index: position + 1,
                    isEnabled: source.isEnabled
                )
                guard let copy = try Snippet.insert(values: { draft }).returning(\.self).fetchAll(database).first else { return nil }
                for (offset, sibling) in siblings.enumerated() {
                    let index = offset > position ? offset + 1 : offset
                    guard sibling.index != index else { continue }
                    try Snippet.where { $0.id.eq(sibling.id) }
                        .update { $0.index = index }
                        .execute(database)
                }
                return copy
            }
        }
    }

    func updateSnippetTitle(_ id: Snippet.ID, title: String) {
        withErrorReporting {
            try database.write { database in
                try Snippet.where { $0.id.eq(id) }
                    .update { $0.title = title }
                    .execute(database)
            }
        }
    }

    func updateSnippetContent(_ id: Snippet.ID, content: String) {
        withErrorReporting {
            try database.write { database in
                try Snippet.where { $0.id.eq(id) }
                    .update { $0.content = content }
                    .execute(database)
            }
        }
    }

    func updateSnippetIsEnabled(_ id: Snippet.ID, isEnabled: Bool) {
        withErrorReporting {
            try database.write { database in
                try Snippet.where { $0.id.eq(id) }
                    .update { $0.isEnabled = isEnabled }
                    .execute(database)
            }
        }
    }

    func updateSnippetIndexes(_ snippetIDs: [Snippet.ID]) {
        withErrorReporting {
            try database.write { database in
                try snippetIDs.enumerated().forEach { index, snippetID in
                    try Snippet.where { $0.id.eq(snippetID) }
                        .update { $0.index = index }
                        .execute(database)
                }
            }
        }
    }

    func moveSnippet(_ id: Snippet.ID, to folderID: SnippetFolder.ID, snippetIDs: [Snippet.ID]) {
        withErrorReporting {
            try database.write { database in
                try Snippet.where { $0.id.eq(id) }
                    .update { $0.folderID = folderID }
                    .execute(database)
                try snippetIDs.enumerated().forEach { index, snippetID in
                    try Snippet.where { $0.id.eq(snippetID) }
                        .update { $0.index = index }
                        .execute(database)
                }
            }
        }
    }

    func deleteSnippet(_ id: Snippet.ID) {
        withErrorReporting {
            try database.write { database in
                try Snippet.delete().where { $0.id.eq(id) }.execute(database)
            }
        }
    }
}

private extension SnippetRepository {
    static func folderDetails(folders: [SnippetFolder], snippets: [Snippet]) -> [SnippetFolderDetail] {
        let snippetsByFolderID = Dictionary(grouping: snippets, by: \.folderID)
        return folders.map { folder in
            SnippetFolderDetail(
                folder: folder,
                snippets: snippetsByFolderID[folder.id] ?? []
            )
        }
    }
}

extension DependencyValues {
    var snippetRepository: SnippetRepositoryProtocol {
        get { self[SnippetRepositoryKey.self] }
        set { self[SnippetRepositoryKey.self] = newValue }
    }

    private enum SnippetRepositoryKey: DependencyKey {
        static let liveValue: any SnippetRepositoryProtocol = SnippetRepository()
    }
}
