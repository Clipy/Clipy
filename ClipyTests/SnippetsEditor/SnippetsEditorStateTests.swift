//
//  SnippetsEditorStateTests.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/14.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import Dependencies
import DependenciesTestSupport
import Testing
@testable import Clipy

@MainActor
@Suite(
    .dependencies {
        try $0.bootstrapDatabase()
    },
    .dependencies {
        $0.snippetRepository = SnippetRepository()
        _ = $0.snippetRepository.insertFolders(
            [
                .init(title: "First", snippets: ["A", "B", "C"].map { .init(title: $0, content: "") }),
                .init(title: "Second", snippets: [])
            ]
        )
    }
)
struct SnippetsEditorStateTests {
    @Dependency(\.snippetRepository)
    private var repository

    @Test
    func addingSnippetsUsesTheSelectedFolder() throws {
        let state = SnippetsEditorState()
        let second = state.folders[1].folder.id
        state.selection = .folder(second)

        state.addSnippet()
        let first = try #require(state.folderDetail(id: second)?.snippets.first)
        #expect(state.selection == .snippet(first.id))

        state.addSnippet()
        let snippets = try #require(state.folderDetail(id: second)?.snippets)
        #expect(snippets.map(\.folderID) == [second, second])
        #expect(snippets.first?.id == first.id)
        #expect(state.selection == snippets.last.map { .snippet($0.id) })
        #expect(state.folders == repository.fetchFolderDetails())
    }

    @Test
    func duplicateSelectsCopyForRenamingAndPersistsOrder() throws {
        let state = SnippetsEditorState()
        let source = state.folders[0].snippets[1]
        #expect(!state.canDuplicateSnippet)
        state.duplicateSnippet()
        #expect(state.folders[0].snippets.count == 3)
        state.selection = .snippet(source.id)
        #expect(state.canDuplicateSnippet)
        state.duplicateSnippet()

        let snippets = state.folders[0].snippets
        #expect(snippets.map(\.title) == ["A", "B", "B", "C"])
        let copy = try #require(snippets.first { $0.index == 2 })
        #expect(copy.id != source.id)
        #expect(state.selection == .snippet(copy.id))
        #expect(state.renameTarget == state.selection)
        #expect(SnippetsEditorState().folders == state.folders)
    }

    @Test
    func importingAppendsFoldersAndPreservesSelection() throws {
        let state = SnippetsEditorState()
        let selected = state.folders[1].folder
        state.selection = .folder(selected.id)
        let version = state.structureVersion
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).xml")
        let xml = """
        <folders>
            <folder>
                <title>Imported</title>
                <snippets/>
            </folder>
        </folders>
        """

        try Data(xml.utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        state.importSnippets(from: url)

        #expect(state.folders.map(\.folder.title) == ["First", "Second", "Imported"])
        #expect(state.folders == repository.fetchFolderDetails())
        #expect(state.selection == .folder(selected.id))
        #expect(state.selectedFolder?.id == selected.id)
        #expect(state.structureVersion == version + 1)
    }

    @Test
    func deletingSelectsNextThenPreviousThenParent() throws {
        let state = SnippetsEditorState()
        let folder = state.folders[0].folder
        let snippets = state.folders[0].snippets.map(\.id)
        state.selection = .snippet(snippets[1])
        state.delete(try #require(state.selection))
        #expect(state.selection == .snippet(snippets[2]))
        state.delete(try #require(state.selection))
        #expect(state.selection == .snippet(snippets[0]))
        state.delete(try #require(state.selection))
        #expect(state.selection == .folder(folder.id))
        #expect(repository.fetchFolderDetail(id: folder.id)?.snippets.isEmpty == true)
    }

    @Test(arguments: [
        SnippetsEditorState.Item.folder(.init(rawValue: UUID())),
        .snippet(.init(rawValue: UUID()))
    ])
    func pasteboardRoundTrip(_ item: SnippetsEditorState.Item) throws {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let writer = try #require(item.makePasteboardItem())
        #expect(writer.types == [SnippetsEditorState.Item.pasteboardType])
        try #require(pasteboard.writeObjects([writer]))
        #expect(SnippetsEditorState.Item.read(from: pasteboard) == item)
    }

    @Test
    func reorderingUsesCurrentPositionsAndPreservesSelection() throws {
        let state = SnippetsEditorState()
        let first = state.folders[0].folder.id
        let second = state.folders[1].folder.id
        let snippet = state.folders[0].snippets[0].id
        #expect(!state.moveFolder(first, to: 1))
        #expect(!state.moveFolder(first, to: 3))
        #expect(state.moveFolder(first, to: 2))
        #expect(state.selection == .folder(first))
        #expect(state.folders.map(\.folder.id) == [second, first])
        #expect(repository.fetchFolderDetails().map(\.folder.id) == [second, first])

        #expect(!state.moveSnippet(snippet, to: first, at: 1))
        #expect(!state.moveSnippet(snippet, to: second, at: 1))
        #expect(state.moveSnippet(snippet, to: first, at: 3))
        #expect(state.folderDetail(id: first)?.snippets.map(\.title) == ["B", "C", "A"])
        #expect(state.moveSnippet(snippet, to: first, at: 1))
        let reordered = try #require(state.folderDetail(id: first)?.snippets)
        #expect(reordered.map(\.title) == ["B", "A", "C"])
        #expect(repository.fetchFolderDetail(id: first)?.snippets.map(\.id) == reordered.map(\.id))

        #expect(state.moveSnippet(snippet, to: second, at: NSOutlineViewDropOnItemIndex))
        #expect(state.selection == .snippet(snippet))
        #expect(state.selectedFolder?.id == second)
        #expect(state.snippet(id: snippet)?.folderID == second)
        let saved = repository.fetchFolderDetails()
        #expect(saved.map { $0.snippets.map(\.title) } == [["A"], ["B", "C"]])
        #expect(state.folders.map(\.folder.id) == saved.map(\.folder.id))
        #expect(state.folders.map { $0.snippets.map(\.id) } == saved.map { $0.snippets.map(\.id) })

        #expect(state.moveSnippet(snippet, to: first, at: 0))
        #expect(state.selectedFolder?.id == first)
        #expect(state.folderDetail(id: second)?.snippets.isEmpty == true)
        #expect(repository.fetchSnippet(id: snippet)?.folderID == first)
    }

    @Test
    func editsFollowIDsAfterMovingAndDeletingItems() throws {
        let state = SnippetsEditorState()
        let source = state.folders[0].folder.id
        let snippet = state.folders[0].snippets[0].id
        let destination = state.folders[1].folder.id
        #expect(state.moveSnippet(snippet, to: destination, at: 0))
        let version = state.structureVersion
        state.selection = .folder(destination)
        state.toggleEnabled(.snippet(snippet))
        #expect(state.selection == .folder(destination))
        state.rename(.snippet(snippet), to: "Edited")
        state.updateContent(of: snippet, content: "Body")
        #expect(state.structureVersion == version)
        let edited = try #require(state.snippet(id: snippet))
        #expect(edited.title == "Edited")
        #expect(edited.content == "Body")
        #expect(!edited.isEnabled)
        #expect(state.folders == repository.fetchFolderDetails())

        state.delete(.snippet(snippet))
        #expect(!state.moveSnippet(snippet, to: source, at: 0))
        state.rename(.snippet(snippet), to: "Late edit")
        state.updateContent(of: snippet, content: "Late body")
        #expect(state.snippet(id: snippet) == nil)
        #expect(state.folders == repository.fetchFolderDetails())
    }

    @Test
    func directExportUsesDatedNameAndRequiresExplicitReplacement() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        #expect(SnippetsXMLFile.directory(at: "") == nil)
        #expect(SnippetsXMLFile.directory(at: folder.path) == nil)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(SnippetsXMLFile.directory(at: folder.path)?.path == folder.path)
        let date = try #require(Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 9, day: 30)))
        let name = SnippetsXMLFile.filename(for: date)
        #expect(name == "snippets_20260930.xml")
        let url = folder.appending(path: name)
        let file = SnippetsEditorState().makeExportFile()
        try file.write(to: url)
        #expect(try SnippetsXMLFile(contentsOf: url).folders == file.folders)
        #expect(SnippetsXMLFile.directory(at: url.path) == nil)
        let empty = SnippetsXMLFile(folderDetails: [])
        #expect(throws: CocoaError.self) { try empty.write(to: url) }
        #expect(try SnippetsXMLFile(contentsOf: url).folders == file.folders)
        try empty.write(to: url, replacingExisting: true)
        #expect(try SnippetsXMLFile(contentsOf: url).folders.isEmpty)
    }
}
