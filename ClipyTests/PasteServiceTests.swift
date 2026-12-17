import AppKit
import Dependencies
import DependenciesTestSupport
import Sharing
import Testing
@testable import Clipy

@MainActor
@Suite(.dependencies {
    try $0.bootstrapDatabase()
    $0.continuousClock = TestClock()
    $0.mainQueue = .immediate
})
struct PasteServiceTests {
    @Test
    func snippetExclusionOnlySkipsClipysOwnWrite() throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let histories = PasteboardHistoryRepository()
        let snippets = SnippetRepository()
        let folder = try #require(snippets.insertFolder())
        let snippet = try #require(snippets.insertSnippet(to: folder.id))
        snippets.updateSnippetContent(snippet.id, content: "Example snippet")

        @Shared(.pastesAutomatically) var pastesAutomatically
        @Shared(.excludesSnippetsFromHistory) var excludesSnippetsFromHistory
        // Exercise the same pasteboard write without sending a paste event to another app.
        $pastesAutomatically.withLock { $0 = false }

        let clipService = withDependencies {
            $0.pasteboard = board
            $0.pasteboardHistoryRepository = histories
            $0.textRecognizer = NoOpTextRecognizer()
        } operation: {
            ClipService()
        }
        let pasteService = withDependencies {
            $0.clipService = clipService
            $0.snippetRepository = snippets
        } operation: {
            PasteService()
        }
        func titles() -> [String] {
            histories.fetchHistoryDetails(sortsByCreatedAt: false, includesThumbnailAsset: false, limit: 10)
                .map(\.history.title)
        }

        board.declareTypes([.string], owner: nil)
        try #require(board.setString("Previous copy", forType: .string))
        clipService.startMonitoring()
        $excludesSnippetsFromHistory.withLock { $0 = true }
        pasteService.paste(id: snippet.id)
        #expect(board.string(forType: .string) == "Example snippet")
        #expect(titles() == ["Previous copy"])

        // Copying the same text again outside the snippet action must still be recorded.
        clipService.withPasteboardMonitoringPaused { pasteboard in
            pasteboard.declareTypes([.string], owner: nil)
            pasteboard.setString("Example snippet", forType: .string)
        }
        #expect(titles().sorted() == ["Example snippet", "Previous copy"])

        $excludesSnippetsFromHistory.withLock { $0 = false }
        snippets.updateSnippetContent(snippet.id, content: "Another snippet")
        pasteService.paste(id: snippet.id)
        #expect(titles().sorted() == ["Another snippet", "Example snippet", "Previous copy"])
    }

    private struct NoOpTextRecognizer: TextRecognizerProtocol {
        func recognizeTextIfNeeded(id: PasteboardHistory.ID) {}
    }
}
