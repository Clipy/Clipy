//
//  SnippetsEditorDetail.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/14.
//
//  Copyright © 2015-2026 Clipy Project.
//

import SwiftUI

struct SnippetsEditorDetail: View {
    let state: SnippetsEditorState

    var body: some View {
        switch state.selection {
        case .folder(let id):
            if let folder = state.folderDetail(id: id)?.folder {
                FolderSettings(state: state, folder: folder)
                    .id(id)
            }
        case .snippet(let id):
            if let snippet = state.snippet(id: id) {
                SnippetsEditorTextView(
                    content: snippet.content,
                    placeholder: String(localized: .SnippetsEditor.pleaseFillInTheContentsOfTheSnippet)
                ) { content in
                    state.updateContent(of: id, content: content)
                }
                .id(id)
            }
        case nil:
            Text(.SnippetsEditor.selectASnippetOrFolder)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct FolderSettings: View {
    let state: SnippetsEditorState
    let folder: SnippetFolder

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Image(systemName: Symbol.folder.rawValue)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(verbatim: folder.title)
                    .lineLimit(2)
                    .help(folder.title)
            }
            .font(.title3.weight(.medium))

            Divider()
                .padding(.bottom, 12)

            Text(.SnippetsEditor.shortcut)
                .fontWeight(.semibold)
            ShortcutRecorder(keyCombo: state.keyCombo(for: folder)) { keyCombo in
                state.updateKeyCombo(keyCombo, for: folder)
            }
            .frame(height: 32)
            .accessibilityLabel(Text(.SnippetsEditor.shortcut))
        }
        .frame(maxWidth: 250)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
