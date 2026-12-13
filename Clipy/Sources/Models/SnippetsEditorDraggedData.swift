//
//  SnippetsEditorDraggedData.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Econa77 on 2016/07/14.
//
//  Copyright © 2015-2018 Clipy Project.
//

import AppKit

enum SnippetsEditorDraggedData: Codable, Equatable {
    case folder(SnippetFolder.ID)
    case snippet(Snippet.ID, folderID: SnippetFolder.ID)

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
