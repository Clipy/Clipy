import AlternativeMenu
import AppKit
import DependenciesTestSupport
import Sharing
import Testing
@testable import Clipy

@MainActor
@Suite(.dependencies)
struct MenuFontSizeTests {
    @Test(arguments: [true, false])
    func appliesSizeToEveryMenuAndSubmenu(numbered: Bool) throws {
        @Shared(.menuFontSize) var menuFontSize
        @Shared(.marksMenuItemsWithNumbers) var marksMenuItemsWithNumbers
        @Shared(.inlineMenuItemLimit) var inlineMenuItemLimit
        @Shared(.addsNumericKeyEquivalents) var addsNumericKeyEquivalents
        $marksMenuItemsWithNumbers.withLock { $0 = numbered }
        $inlineMenuItemLimit.withLock { $0 = 1 }
        $addsNumericKeyEquivalents.withLock { $0 = true }
        $menuFontSize.withLock { $0 = .pt24 }

        let builder = NSMenuBuilder()
        let histories = [detail("First"), detail("Second")]
        let folder = SnippetFolder(id: .init(rawValue: UUID()), title: "Folder", index: 0, isEnabled: true)
        let snippet = Snippet(id: .init(rawValue: UUID()), folderID: folder.id, title: "Snippet", content: "Text", index: 0, isEnabled: true)
        let snippets = SnippetFolderDetail(folder: folder, snippets: [snippet])

        let main = builder.makeMainMenu(histories: histories, folders: [snippets])
        let history = builder.makeHistoryMenu(details: histories)
        let snippetMenu = builder.makeSnippetMenu(details: [snippets])
        let folderMenu = try #require(builder.makeSnippetFolderMenu(detail: snippets))
        let converted = AlternativeMenu(nativeItems: main.items) { _, _ in }
        #expect(converted.font?.pointSize == 24)
        let submenus = main.items.compactMap(\.submenu)
        #expect(submenus.count == 2)
        for menu in [main, history, snippetMenu, folderMenu] + submenus {
            #expect(menu.font.pointSize == 24)
        }
        let first = try #require(main.items.first { $0.representedObject as? PasteboardHistory.ID == histories[0].history.id })
        let group = try #require(main.item(withTitle: "2 - 2"))
        let second = try #require(group.submenu?.items.first)
        let snippetItem = try #require(main.item(withTitle: folder.title)?.submenu?.items.first)
        #expect(first.title == (numbered ? "1. First" : "First"))
        #expect(first.keyEquivalent == "1")
        #expect(snippetItem.title == (numbered ? "1. Snippet" : "Snippet"))
        #expect(main.items.contains { $0.keyEquivalent == "," })
        for item in [first, group, second, snippetItem] {
            let title = try #require(item.attributedTitle)
            let digitFont = title.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
            if numbered || item === group {
                #expect(digitFont?.pointSize == 24)
            } else {
                #expect(digitFont == nil)
            }
        }
    }

    @Test
    func updatingSizeRefreshesSymbolsAndRestoresSystemFont() throws {
        @Shared(.menuFontSize) var menuFontSize
        let builder = NSMenuBuilder()
        let search = AlternativeMenuBuilder(nativeBuilder: builder)
        $menuFontSize.withLock { $0 = .pt32 }
        let large = builder.makeHistoryMenu(details: [detail("Title")])
        let largeIcon = try #require(large.items.last?.image)

        $menuFontSize.withLock { $0 = .system }
        let restored = builder.makeHistoryMenu(details: [detail("Title")])
        let smallIcon = try #require(restored.items.last?.image)
        #expect(large.font.pointSize == 32)
        #expect(restored.font == NSMenu().font)
        #expect(largeIcon.size.width > smallIcon.size.width)
        #expect(search.minimumSymbolColumnWidth(for: large.font) > search.minimumSymbolColumnWidth(for: restored.font))
    }

    private func detail(_ title: String) -> PasteboardHistoryDetail {
        PasteboardHistoryDetail(
            history: PasteboardHistory(
                id: .init(rawValue: title), contentHash: title, title: title, ocrText: nil,
                pasteboardTypes: [.string], createdAt: 1, updateAt: 1, deviceID: nil
            ),
            thumbnailAsset: nil
        )
    }
}
