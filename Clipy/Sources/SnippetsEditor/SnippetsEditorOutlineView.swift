//
//  SnippetsEditorOutlineView.swift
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
import Sharing
import SwiftUI

struct SnippetsEditorOutlineView: NSViewRepresentable {
    let state: SnippetsEditorState

    func makeCoordinator() -> Coordinator {
        Coordinator(state: state)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let outlineView = OutlineView()
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("SnippetsEditorColumn"))
        column.resizingMask = .autoresizingMask
        outlineView.addTableColumn(column)
        outlineView.outlineTableColumn = column
        outlineView.headerView = nil
        outlineView.style = .inset
        outlineView.backgroundColor = .clear
        outlineView.rowSizeStyle = .default
        outlineView.focusRingType = .none
        outlineView.autoresizesOutlineColumn = false
        outlineView.registerForDraggedTypes([SnippetsEditorState.Item.pasteboardType])
        outlineView.dataSource = context.coordinator
        outlineView.delegate = context.coordinator
        context.coordinator.outlineView = outlineView

        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.documentView = outlineView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.state = state
        context.coordinator.update()
    }
}

private extension SnippetsEditorOutlineView {
    final class OutlineView: NSOutlineView {
        override func validateProposedFirstResponder(_ responder: NSResponder, for event: NSEvent?) -> Bool {
            // AppKit can schedule a delayed edit even when it returns false for a selected row.
            if responder is NSTextField, let event,
               event.type == .rightMouseDown || (event.type == .leftMouseDown && event.modifierFlags.contains(.control)) {
                return false
            }
            return super.validateProposedFirstResponder(responder, for: event)
        }

        override func menu(for event: NSEvent) -> NSMenu? {
            let row = row(at: convert(event.locationInWindow, from: nil))
            guard row >= 0, let node = item(atRow: row) as? NSTreeNode,
                  let item = node.representedObject as? SnippetsEditorState.Item,
                  let attributes = (delegate as? Coordinator)?.state.attributes(for: item) else { return nil }
            @Shared(.menuFontSize) var menuFontSize
            let menu = NSMenu(font: menuFontSize.font)
            func add(_ title: LocalizedStringResource, action: Selector) {
                let entry = menu.addItem(withTitle: String(localized: title), action: action, keyEquivalent: "")
                entry.target = delegate
                entry.representedObject = node
            }
            add(attributes.isEnabled ? .SnippetsEditor.disable : .SnippetsEditor.enable, action: #selector(Coordinator.toggleEnabled))
            menu.addItem(.separator())
            add(.SnippetsEditor.deleteMenuItem, action: #selector(Coordinator.confirmDelete))
            return menu
        }
    }
}

extension SnippetsEditorOutlineView {
    @MainActor
    final class Coordinator: NSObject {
        var state: SnippetsEditorState
        weak var outlineView: NSOutlineView?
        private var lastStructureVersion: Int?
        private var isSyncingSelection = false

        /// NSOutlineView tracks expansion and selection by object identity across reloads.
        /// Reuse one node per stable ID, even when a value changes or a snippet moves to another folder.
        /// The editor state owns the SQLiteData values so nodes never hold stale copies of them.
        private var nodes: [SnippetsEditorState.Item: NSTreeNode] = [:]

        init(state: SnippetsEditorState) {
            self.state = state
            super.init()
        }

        private func node(for item: SnippetsEditorState.Item) -> NSTreeNode {
            if let node = nodes[item] { return node }
            let node = NSTreeNode(representedObject: item)
            nodes[item] = node
            return node
        }

        func update() {
            guard let outlineView else { return }
            isSyncingSelection = true
            defer { isSyncingSelection = false }
            if lastStructureVersion != state.structureVersion {
                lastStructureVersion = state.structureVersion
                outlineView.reloadData()
            }
            guard let selection = state.selection else { return }
            if case .snippet = selection, let folder = state.selectedFolder {
                let parent = node(for: .folder(folder.id))
                if !outlineView.isItemExpanded(parent) {
                    outlineView.expandItem(parent)
                }
            }
            let row = outlineView.row(forItem: node(for: selection))
            guard row >= 0 else { return }
            if row != outlineView.selectedRow {
                outlineView.selectRowIndexes([row], byExtendingSelection: false)
                outlineView.scrollRowToVisible(row)
            }
            let isEnabled = state.attributes(for: selection)?.isEnabled ?? false
            let cell = outlineView.view(atColumn: 0, row: row, makeIfNecessary: false) as? SnippetsEditorOutlineCell
            cell?.isItemEnabled = isEnabled
            if state.renameTarget == selection {
                state.renameTarget = nil
                outlineView.editSelectedTitle()
            }
        }

        // MARK: - Context Menu
        @objc fileprivate func toggleEnabled(_ sender: NSMenuItem) {
            guard let item = SnippetsEditorState.Item(outlineItem: sender.representedObject) else { return }
            state.toggleEnabled(item)
            outlineView?.reloadItem(sender.representedObject)
        }

        @objc fileprivate func confirmDelete(_ sender: NSMenuItem) {
            state.deleteTarget = SnippetsEditorState.Item(outlineItem: sender.representedObject)
        }
    }
}

extension SnippetsEditorOutlineView.Coordinator: NSOutlineViewDelegate {
    func outlineView(_ outlineView: NSOutlineView, typeSelectStringFor tableColumn: NSTableColumn?, item: Any) -> String? {
        guard let item = SnippetsEditorState.Item(outlineItem: item) else { return nil }
        return state.attributes(for: item)?.title
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let item = SnippetsEditorState.Item(outlineItem: item), let attributes = state.attributes(for: item) else { return nil }
        let cell = outlineView.makeView(
            withIdentifier: SnippetsEditorOutlineCell.reuseIdentifier,
            owner: self
        ) as? SnippetsEditorOutlineCell ?? SnippetsEditorOutlineCell(frame: .zero)
        cell.configure(with: item, title: attributes.title, isEnabled: attributes.isEnabled) { [state] title in
            state.rename(item, to: title)
        }
        return cell
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !isSyncingSelection, let outlineView else { return }
        state.selection = SnippetsEditorState.Item(outlineItem: outlineView.item(atRow: outlineView.selectedRow))
    }
}

extension SnippetsEditorOutlineView.Coordinator: NSOutlineViewDataSource {
    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        switch SnippetsEditorState.Item(outlineItem: item) {
        case .folder(let id):
            state.folderDetail(id: id)?.snippets.count ?? 0
        case .snippet:
            0
        case nil:
            state.folders.count
        }
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        self.outlineView(outlineView, numberOfChildrenOfItem: item) > 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        switch SnippetsEditorState.Item(outlineItem: item) {
        case .folder(let id):
            state.folderDetail(id: id).map { node(for: .snippet($0.snippets[index].id)) } as Any
        case .snippet, nil:
            node(for: .folder(state.folders[index].folder.id))
        }
    }

    // MARK: - Drag and Drop
    func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> NSPasteboardWriting? {
        SnippetsEditorState.Item(outlineItem: item)?.makePasteboardItem()
    }

    func outlineView(_ outlineView: NSOutlineView, validateDrop info: NSDraggingInfo, proposedItem item: Any?, proposedChildIndex index: Int) -> NSDragOperation {
        guard let draggedItem = draggedItem(from: info) else { return NSDragOperation() }

        switch (draggedItem, SnippetsEditorState.Item(outlineItem: item)) {
        case (.folder, .folder):
            guard let item else { return NSDragOperation() }
            let index = outlineView.childIndex(forItem: item)
            guard index >= 0 else { return NSDragOperation() }
            outlineView.setDropItem(nil, dropChildIndex: index)
            return .move
        case (.folder, nil) where item == nil:
            return .move
        case (.snippet, .folder):
            return .move
        default:
            return NSDragOperation()
        }
    }

    func outlineView(_ outlineView: NSOutlineView, acceptDrop info: NSDraggingInfo, item: Any?, childIndex index: Int) -> Bool {
        guard let draggedItem = draggedItem(from: info) else { return false }

        switch draggedItem {
        case .folder(let id):
            return state.moveFolder(id, to: index)
        case .snippet(let id):
            guard case .folder(let folderID) = SnippetsEditorState.Item(outlineItem: item) else { return false }
            return state.moveSnippet(id, to: folderID, at: index)
        }
    }

    private func draggedItem(from info: NSDraggingInfo) -> SnippetsEditorState.Item? {
        guard let outlineView, info.draggingSource as? NSOutlineView === outlineView else { return nil }
        return SnippetsEditorState.Item.read(from: info.draggingPasteboard)
    }
}

// MARK: - Pasteboard
extension SnippetsEditorState.Item {
    static let pasteboardType = NSPasteboard.PasteboardType(rawValue: "com.clipy-app.Clipy.snippets-editor-item")

    func makePasteboardItem() -> NSPasteboardItem? {
        guard let data = try? PropertyListEncoder().encode(self) else { return nil }
        let item = NSPasteboardItem()
        guard item.setData(data, forType: Self.pasteboardType) else { return nil }
        return item
    }

    static func read(from pasteboard: NSPasteboard) -> Self? {
        guard let data = pasteboard.data(forType: pasteboardType) else { return nil }
        return try? PropertyListDecoder().decode(Self.self, from: data)
    }
}

private extension SnippetsEditorState.Item {
    init?(outlineItem: Any?) {
        guard let item = (outlineItem as? NSTreeNode)?.representedObject as? Self else { return nil }
        self = item
    }
}

private extension NSOutlineView {
    func editSelectedTitle() {
        let row = selectedRow
        guard row >= 0 else { return }
        scrollRowToVisible(row)
        editColumn(0, row: row, with: nil, select: true)
    }
}
