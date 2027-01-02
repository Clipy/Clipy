//
//  SnippetsEditor.swift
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
import UniformTypeIdentifiers

struct SnippetsEditor: View {
    static let minimumContentSize = CGSize(width: 880, height: 600)

    @Shared(.snippetExportDirectoryPath)
    private var snippetExportDirectoryPath
    @State private var importDirectory: URL?
    @State private var state = SnippetsEditorState()
    @State private var isImporting = false
    @State private var isExporting = false
    @State private var exportFile: SnippetsXMLFile?

    var body: some View {
        GeometryReader { proxy in
            NavigationSplitView(columnVisibility: .constant(.all)) {
                SnippetsEditorOutlineView(state: state)
                    .splitViewCollapseDisabled()
                    .toolbar(removing: .sidebarToggle)
                    .navigationSplitViewColumnWidth(
                        min: 150,
                        ideal: 250,
                        max: max(150, proxy.size.width / 2)
                    )
            } detail: {
                SnippetsEditorDetail(state: state)
                    .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .textBackgroundColor))
            }
            .navigationSplitViewStyle(.balanced)
        }
        .frame(minWidth: Self.minimumContentSize.width, minHeight: Self.minimumContentSize.height)
        .toolbar {
            ToolbarItem {
                Button(.SnippetsEditor.addSnippet, systemImage: Symbol.textBadgePlus.rawValue, action: state.addSnippet)
                    .disabled(state.selectedFolder == nil)
            }
            ToolbarItem {
                Button(.SnippetsEditor.duplicateSnippet, systemImage: Symbol.plusSquareOnSquare.rawValue, action: state.duplicateSnippet)
                    .disabled(!state.canDuplicateSnippet)
            }
            ToolbarItem {
                Button(.SnippetsEditor.addFolder, systemImage: Symbol.folderBadgePlus.rawValue, action: state.addFolder)
            }
            ToolbarItem {
                Button(.SnippetsEditor.delete, systemImage: Symbol.trash.rawValue) {
                    state.deleteTarget = state.selection
                }
                .disabled(state.selection == nil)
            }
            ToolbarItem {
                Button(.SnippetsEditor.enableDisable, systemImage: Symbol.checkmarkCircle.rawValue) {
                    if let selection = state.selection {
                        state.toggleEnabled(selection)
                    }
                }
                .disabled(state.selection == nil)
            }
            ToolbarItem {
                Button(.SnippetsEditor.import, systemImage: Symbol.squareAndArrowDown.rawValue) {
                    importDirectory = SnippetsXMLFile.directory(at: snippetExportDirectoryPath)
                    isImporting = true
                }
            }
            ToolbarItem {
                Button(.SnippetsEditor.export, systemImage: Symbol.squareAndArrowUp.rawValue, action: exportSnippets)
            }
        }
        .fileImporter(
            isPresented: $isImporting,
            allowedContentTypes: [.xml],
            onCompletion: { result in
                guard case .success(let url) = result else {
                    NSSound.beep()
                    return
                }
                state.importSnippets(from: url)
            }
        )
        .fileExporter(
            isPresented: $isExporting,
            item: exportFile,
            defaultFilename: "snippets.xml",
            onCompletion: { result in
                exportFile = nil
                guard case .failure = result else { return }
                NSSound.beep()
            },
            onCancellation: {
                exportFile = nil
            }
        )
        .fileDialogDefaultDirectory(importDirectory ?? URL(fileURLWithPath: NSHomeDirectory()))
        .alert(
            state.deleteTarget?.deleteTitle ?? "",
            item: $state.deleteTarget
        ) { item in
            Button(.SnippetsEditor.delete, role: .destructive) {
                state.delete(item)
            }
        } message: { _ in
            Text(.SnippetsEditor.areYouSureWantToDeleteThisItem)
        }
    }

    private func exportSnippets() {
        let file = state.makeExportFile()
        if let folder = SnippetsXMLFile.directory(at: snippetExportDirectoryPath) {
            let url = folder.appending(path: SnippetsXMLFile.filename(for: Date()))
            do {
                do {
                    try file.write(to: url)
                } catch CocoaError.fileWriteFileExists {
                    let alert = NSAlert()
                    alert.messageText = String(localized: .SnippetsEditor.replaceTheExistingFile)
                    alert.informativeText = url.path
                    alert.addButton(withTitle: String(localized: .SnippetsEditor.cancel))
                    alert.addButton(withTitle: String(localized: .SnippetsEditor.replace)).hasDestructiveAction = true
                    guard alert.runModal() == .alertSecondButtonReturn else { return }
                    try file.write(to: url, replacingExisting: true)
                }
                return
            } catch {
                NSSound.beep()
            }
        }
        // Preserve the standard Save dialog if no usable destination is available.
        importDirectory = nil
        exportFile = file
        isExporting = true
    }
}

private extension SnippetsEditorState.Item {
    var deleteTitle: String {
        switch self {
        case .folder: String(localized: .SnippetsEditor.deleteFolder)
        case .snippet: String(localized: .SnippetsEditor.deleteSnippet)
        }
    }
}
