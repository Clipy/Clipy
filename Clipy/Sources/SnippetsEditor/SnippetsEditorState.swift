//
//  SnippetsEditorState.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/07/05.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import Dependencies
import Magnet
import SwiftUI

@MainActor
@Observable
final class SnippetsEditorState {
    enum Item: Codable, Hashable {
        case folder(SnippetFolder.ID)
        case snippet(Snippet.ID)
    }

    // MARK: - Properties
    var selection: Item? {
        didSet {
            if selection != oldValue {
                renameTarget = nil
            }
        }
    }
    var deleteTarget: Item?
    private(set) var folders: [SnippetFolderDetail] = []
    private(set) var structureVersion = 0
    @ObservationIgnored
    var renameTarget: Item?
    @ObservationIgnored
    @Dependency(\.snippetRepository)
    private var snippetRepository
    @ObservationIgnored
    @Dependency(\.hotKeyService)
    private var hotKeyService

    var selectedFolder: SnippetFolder? {
        switch selection {
        case .folder(let id):
            folderDetail(id: id)?.folder
        case .snippet(let id):
            folders.first { detail in
                detail.snippets.contains { $0.id == id }
            }?.folder
        case nil:
            nil
        }
    }

    // MARK: - Initialize
    init() {
        folders = snippetRepository.fetchFolderDetails()
        selection = folders.first.map { .folder($0.folder.id) }
    }

    // MARK: - Lookup
    private func folderIndex(id: SnippetFolder.ID) -> Int? {
        folders.firstIndex { $0.folder.id == id }
    }

    private func snippetIndex(id: Snippet.ID) -> (folderIndex: Int, snippetIndex: Int)? {
        for (folderIndex, detail) in folders.enumerated() {
            if let snippetIndex = detail.snippets.firstIndex(where: { $0.id == id }) {
                return (folderIndex, snippetIndex)
            }
        }
        return nil
    }

    func folderDetail(id: SnippetFolder.ID) -> SnippetFolderDetail? {
        folders.first { $0.folder.id == id }
    }

    func snippet(id: Snippet.ID) -> Snippet? {
        folders.lazy.flatMap(\.snippets).first { $0.id == id }
    }

    func attributes(for item: Item) -> (title: String, isEnabled: Bool)? {
        switch item {
        case .folder(let id):
            folderDetail(id: id).map { ($0.folder.title, $0.folder.isEnabled) }
        case .snippet(let id):
            snippet(id: id).map { ($0.title, $0.isEnabled) }
        }
    }
}

// MARK: - Add / Delete / Status
extension SnippetsEditorState {
    func addSnippet() {
        guard let folder = selectedFolder, let index = folderIndex(id: folder.id),
              let snippet = snippetRepository.insertSnippet(to: folder.id) else {
            NSSound.beep()
            return
        }
        folders[index].snippets.append(snippet)
        structureVersion += 1
        selection = .snippet(snippet.id)
        renameTarget = selection
    }

    var canDuplicateSnippet: Bool {
        guard case .snippet(let id) = selection else { return false }
        return snippetIndex(id: id) != nil
    }

    func duplicateSnippet() {
        guard case .snippet(let id) = selection, let (folderIndex, _) = snippetIndex(id: id) else { return }
        guard let copy = snippetRepository.duplicateSnippet(id),
              let detail = snippetRepository.fetchFolderDetail(id: copy.folderID) else {
            NSSound.beep()
            return
        }
        folders[folderIndex] = detail
        structureVersion += 1
        selection = .snippet(copy.id)
        renameTarget = selection
    }

    func addFolder() {
        guard let folder = snippetRepository.insertFolder() else {
            NSSound.beep()
            return
        }
        folders.append(SnippetFolderDetail(folder: folder, snippets: []))
        structureVersion += 1
        selection = .folder(folder.id)
        renameTarget = selection
    }

    func delete(_ item: Item) {
        switch item {
        case .folder(let id):
            guard let index = folderIndex(id: id) else { return }
            let removesSelection = selectedFolder?.id == id
            snippetRepository.deleteFolder(id)
            hotKeyService.unregisterSnippetHotKey(with: id.uuidString)
            folders.remove(at: index)
            if removesSelection {
                selection = (folders.dropFirst(index).first ?? folders.last).map { .folder($0.folder.id) }
            }
        case .snippet(let id):
            guard let (folderIndex, snippetIndex) = snippetIndex(id: id) else { return }
            snippetRepository.deleteSnippet(id)
            folders[folderIndex].snippets.remove(at: snippetIndex)
            if selection == item {
                let detail = folders[folderIndex]
                let next = detail.snippets.dropFirst(snippetIndex).first ?? detail.snippets.last
                selection = next.map { .snippet($0.id) } ?? .folder(detail.folder.id)
            }
        }
        structureVersion += 1
    }

    func toggleEnabled(_ item: Item) {
        switch item {
        case .folder(let id):
            guard let index = folderIndex(id: id) else { return }
            folders[index].folder.isEnabled.toggle()
            snippetRepository.updateFolderIsEnabled(id, isEnabled: folders[index].folder.isEnabled)
        case .snippet(let id):
            guard let (folderIndex, snippetIndex) = snippetIndex(id: id) else { return }
            folders[folderIndex].snippets[snippetIndex].isEnabled.toggle()
            snippetRepository.updateSnippetIsEnabled(id, isEnabled: folders[folderIndex].snippets[snippetIndex].isEnabled)
        }
    }
}

// MARK: - Rename / Content / Shortcut
extension SnippetsEditorState {
    func rename(_ item: Item, to title: String) {
        switch item {
        case .folder(let id):
            guard let index = folderIndex(id: id) else { return }
            guard folders[index].folder.title != title else { return }
            folders[index].folder.title = title
            snippetRepository.updateFolderTitle(id, title: title)
        case .snippet(let id):
            guard let (folderIndex, snippetIndex) = snippetIndex(id: id) else { return }
            guard folders[folderIndex].snippets[snippetIndex].title != title else { return }
            folders[folderIndex].snippets[snippetIndex].title = title
            snippetRepository.updateSnippetTitle(id, title: title)
        }
    }

    func updateContent(of id: Snippet.ID, content: String) {
        guard let (folderIndex, snippetIndex) = snippetIndex(id: id) else { return }
        guard folders[folderIndex].snippets[snippetIndex].content != content else { return }
        folders[folderIndex].snippets[snippetIndex].content = content
        snippetRepository.updateSnippetContent(id, content: content)
    }

    func keyCombo(for folder: SnippetFolder) -> KeyCombo? {
        hotKeyService.snippetKeyCombo(forIdentifier: folder.id.uuidString)
    }

    func updateKeyCombo(_ keyCombo: KeyCombo?, for folder: SnippetFolder) {
        guard let keyCombo else {
            hotKeyService.unregisterSnippetHotKey(with: folder.id.uuidString)
            return
        }
        hotKeyService.registerSnippetHotKey(with: folder.id.uuidString, keyCombo: keyCombo)
    }
}

// MARK: - Drag and Drop
extension SnippetsEditorState {
    func moveFolder(_ id: SnippetFolder.ID, to index: Int) -> Bool {
        guard let sourceIndex = folderIndex(id: id) else { return false }
        guard (0...folders.count).contains(index), index != sourceIndex, index != sourceIndex + 1 else { return false }
        folders.move(fromOffsets: [sourceIndex], toOffset: index)
        snippetRepository.updateFolderIndexes(folders.map(\.folder.id))
        structureVersion += 1
        selection = .folder(id)
        return true
    }

    func moveSnippet(_ id: Snippet.ID, to folderID: SnippetFolder.ID, at index: Int) -> Bool {
        guard let (sourceFolderIndex, sourceIndex) = snippetIndex(id: id),
              let targetFolderIndex = folderIndex(id: folderID) else { return false }
        if sourceFolderIndex == targetFolderIndex {
            guard (0...folders[sourceFolderIndex].snippets.count).contains(index), index != sourceIndex, index != sourceIndex + 1 else { return false }
            folders[sourceFolderIndex].snippets.move(fromOffsets: [sourceIndex], toOffset: index)
            snippetRepository.updateSnippetIndexes(folders[targetFolderIndex].snippets.map(\.id))
        } else {
            let destination = index == NSOutlineViewDropOnItemIndex ? 0 : index
            guard (0...folders[targetFolderIndex].snippets.count).contains(destination) else { return false }
            var snippet = folders[sourceFolderIndex].snippets.remove(at: sourceIndex)
            snippet.folderID = folderID
            folders[targetFolderIndex].snippets.insert(snippet, at: destination)
            snippetRepository.moveSnippet(id, to: folderID, snippetIDs: folders[targetFolderIndex].snippets.map(\.id))
        }
        structureVersion += 1
        selection = .snippet(id)
        return true
    }
}

// MARK: - Import / Export
extension SnippetsEditorState {
    func importSnippets(from url: URL) {
        do {
            let document = try SnippetsXMLFile(contentsOf: url)
            guard let folderDetails = snippetRepository.insertFolders(document.folders) else {
                NSSound.beep()
                return
            }
            folders.append(contentsOf: folderDetails)
            structureVersion += 1
        } catch {
            NSSound.beep()
        }
    }

    func makeExportFile() -> SnippetsXMLFile {
        SnippetsXMLFile(folderDetails: folders)
    }
}
