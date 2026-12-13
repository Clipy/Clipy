import AppKit
import Testing
@testable import Clipy

@MainActor
@Suite
struct SnippetsEditorDraggedDataTests {
    @Test(arguments: [
        SnippetsEditorDraggedData.folder(.init(rawValue: UUID())),
        .snippet(.init(rawValue: UUID()), folderID: .init(rawValue: UUID()))
    ])
    func pasteboardRoundTrip(_ draggedData: SnippetsEditorDraggedData) throws {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let item = try #require(draggedData.makePasteboardItem())
        #expect(item.types == [SnippetsEditorDraggedData.pasteboardType])
        try #require(pasteboard.writeObjects([item]))
        #expect(SnippetsEditorDraggedData.read(from: pasteboard) == draggedData)
    }
}
