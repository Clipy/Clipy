//
//  SnippetMacroSession.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/18.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import Dependencies
import Sharing

extension SnippetMacro.Template {
    @MainActor
    func expand(using pasteboard: any PasteboardProtocol) throws(SnippetMacro.ExpansionError) -> SnippetMacro.Expansion {
        @Dependency(\.pasteboardHistoryRepository) var historyRepository
        @Shared(.reordersClipsAfterPasting) var reordersClipsAfterPasting
        @Shared(.maximumHistoryCount) var maximumHistoryCount

        guard historyLimit <= maximumHistoryCount else {
            throw .unavailableText
        }

        var remainingBytes = SnippetMacro.maximumInputBytes
        var isConcealed = false
        var expansion = try expand(
            history: { indices in
                guard let history = historyRepository.fetchTexts(
                    at: indices,
                    sortsByCreatedAt: !reordersClipsAfterPasting,
                    maximumBytes: remainingBytes
                ) else {
                    return nil
                }
                remainingBytes -= history.byteCount
                if history.isConcealed {
                    isConcealed = true
                }
                return history.texts
            },
            clipboard: {
                let changeCount = pasteboard.changeCount
                guard let types = pasteboard.types,
                      let type = NSPasteboard.preferredTextType(in: types) else {
                    return nil
                }
                // The pasteboard root can join multiple strings with newlines.
                let data = if let item = pasteboard.pasteboardItems?.first(where: { $0.types.contains(type) }) {
                    item.data(forType: type)
                } else {
                    pasteboard.data(forType: type)
                }
                guard let data, pasteboard.changeCount == changeCount, data.count <= remainingBytes else {
                    return nil
                }
                remainingBytes -= data.count
                if types.contains(.concealed) {
                    isConcealed = true
                }
                return String(data: data, encoding: .utf8)
            }
        )
        expansion.isConcealed = isConcealed
        return expansion
    }
}
