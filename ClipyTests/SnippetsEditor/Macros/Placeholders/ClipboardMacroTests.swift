//
//  ClipboardMacroTests.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/17.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import Dependencies
import DependenciesTestSupport
import Sharing
import Testing
@testable import Clipy

struct ClipboardMacroTests {
    @Test
    func clipboardIsReadOnceBeforeIndependentConversions() throws {
        var reads = 0
        let result = try SnippetMacro.Template("{{clipboard|trim|uppercase}}/{{clipboard}}").expand(clipboard: {
            reads += 1
            return " Word "
        })
        #expect(reads == 1)
        #expect(result.text == "WORD/ Word ")
    }

    @MainActor
    @Test(
        .dependencies { try $0.bootstrapDatabase() },
        .dependencies { $0.pasteboardHistoryRepository = PasteboardHistoryRepository() }
    )
    func clipboardAndHistoryShareTheInputLimitInEitherOrder() throws {
        @Dependency(\.pasteboardHistoryRepository) var histories
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }

        let text = "€"
        let history = try #require(PasteboardContent(assets: [.init(type: .string, data: Data(text.utf8))]))
        histories.save(id: .init(rawValue: history.hash), content: history, updateAt: 1)

        let clipboardFirst = SnippetMacro.Template("{{clipboard|length}}/{{history:1}}")
        let historyFirst = SnippetMacro.Template("{{history:1}}/{{clipboard|length}}")
        let count = 10 * 1024 * 1024 - text.utf8.count
        var data = Data(repeating: UInt8(ascii: "a"), count: count)
        try #require(pasteboard.setData(data, forType: .string))
        #expect(try clipboardFirst.expand(using: pasteboard).text == "\(count)/€")
        #expect(try historyFirst.expand(using: pasteboard).text == "€/\(count)")

        data.append(UInt8(ascii: "a"))
        pasteboard.clearContents()
        try #require(pasteboard.setData(data, forType: .string))
        for template in [clipboardFirst, historyFirst] {
            #expect(throws: SnippetMacro.ExpansionError.unavailableText) {
                try template.expand(using: pasteboard)
            }
        }
    }

    @MainActor
    @Test(
        .dependencies {
            try $0.bootstrapDatabase()
            $0.mainQueue = .immediate
            $0.pasteboard = NSPasteboard.withUniqueName()
        },
        .dependencies {
            $0.pasteboardHistoryRepository = PasteboardHistoryRepository()
            $0.snippetRepository = SnippetRepository()
            $0.clipService = ClipService()
        },
        arguments: [false, true], [false, true]
    )
    func expansionInheritsConcealmentFromReferencedSources(clipboardIsConcealed: Bool, historyIsConcealed: Bool) throws {
        @Dependency(\.pasteboard) var pasteboard
        @Dependency(\.pasteboardHistoryRepository) var histories
        @Dependency(\.snippetRepository) var snippets
        @Shared(.pastesAutomatically) var pastesAutomatically
        $pastesAutomatically.withLock { $0 = false }
        defer { pasteboard.clearContents() }

        var clipboardAssets: [PasteboardContent.Asset] = [
            .init(type: .string, data: Data(" First ".utf8))
        ]
        if clipboardIsConcealed {
            clipboardAssets.append(.init(type: .concealed, data: Data()))
        }
        let clipboard = try #require(PasteboardContent(assets: clipboardAssets))

        var historyAssets = [PasteboardContent.Asset(type: .string, data: Data("Second".utf8))]
        if historyIsConcealed {
            historyAssets.append(.init(type: .concealed, data: Data()))
        }
        let history = try #require(PasteboardContent(assets: historyAssets))
        histories.save(id: .init(rawValue: history.hash), content: history, updateAt: 1)

        let folder = try #require(snippets.insertFolder())
        let snippet = try #require(snippets.insertSnippet(to: folder.id))
        let service = PasteService()
        for (template, expectedText, isConcealed) in [
            ("{{clipboard}}", " First ", clipboardIsConcealed),
            ("{{history:1}}", "Second", historyIsConcealed),
            ("{{clipboard|trim}}/{{history:1|uppercase}}", "First/SECOND", clipboardIsConcealed || historyIsConcealed)
        ] {
            try #require(clipboard.writeObjects(to: pasteboard))
            snippets.updateSnippetContent(snippet.id, content: template)
            service.paste(id: snippet.id)

            let result = try #require(pasteboard.pasteboardItems?.first)
            #expect(result.string(forType: .string) == expectedText)
            #expect(result.types.contains(.concealed) == isConcealed)
        }
    }
}
