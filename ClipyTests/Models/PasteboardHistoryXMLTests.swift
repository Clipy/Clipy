//
//  PasteboardHistoryXMLTests.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2026 Clipy Project.
//

import CoreTransferable
import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Clipy

struct PasteboardHistoryXMLTests {
    @Test
    func readsXMLFile() throws {
        // Leading/trailing whitespace, line breaks and escaped characters are kept.
        let xml = """
        <?xml version="1.0" encoding="utf-8" standalone="no"?>
        <histories>
        \t<history>
        \t\t<content>First</content>
        \t</history>
        \t<history>
        \t\t<content>  indented
        second line\t</content>
        \t</history>
        \t<history>
        \t\t<content>&lt;tag attr=&quot;1&quot;&gt; &amp; &apos;quote&apos;</content>
        \t</history>
        </histories>
        """

        let file = try readXML(Data(xml.utf8))

        #expect(file.contents == ["First", "  indented\nsecond line\t", "<tag attr=\"1\"> & 'quote'"])
    }

    @Test
    func readingXMLFileSkipsEmptyAndUnknownElements() throws {
        let xml = """
        <histories>
            <history><content></content></history>
            <history></history>
            <other><content>Ignored</content></other>
            <history><content>Kept</content></history>
        </histories>
        """

        let file = try readXML(Data(xml.utf8))

        #expect(file.contents == ["Kept"])
    }

    @Test(arguments: [
        "not xml",
        "<folders><folder><title>Snippets</title></folder></folders>"
    ])
    func readingInvalidXMLFileThrows(_ xml: String) {
        #expect(throws: PasteboardHistoryXMLFile.ImportError.invalidDocument) {
            try readXML(Data(xml.utf8))
        }
    }

    @Test
    func exportedXMLFileCanBeRead() async throws {
        let contents = ["Plain", " <xml> & \"quotes\"\nnext line ", "📝"]

        let data = try await exportedData(PasteboardHistoryXMLFile(contents: contents))

        #expect(try readXML(data).contents == contents)
    }

    @Test
    func readingXMLFileRemovesInvalidControlCharacters() throws {
        let xml = "<histories><history><content>A\u{1B}B&#x1B;C\tD</content></history></histories>"

        let file = try readXML(Data(xml.utf8))

        #expect(file.contents == ["ABC\tD"])
    }

    @Test
    func exportedXMLFileWithControlCharactersCanBeRead() async throws {
        let file = PasteboardHistoryXMLFile(contents: ["\u{1B}[31mRed\u{0}", "\u{1B}", "Plain"])

        let data = try await exportedData(file)

        // A history with only control characters becomes empty, so it is skipped.
        #expect(try readXML(data).contents == ["[31mRed", "Plain"])
    }

    private func readXML(_ data: Data) throws -> PasteboardHistoryXMLFile {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).xml")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        return try PasteboardHistoryXMLFile(contentsOf: url)
    }

    private func exportedData(_ file: PasteboardHistoryXMLFile) async throws -> Data {
        let provider = NSItemProvider()
        provider.register(file)
        let (data, error) = await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(for: .xml) { data, error in
                continuation.resume(returning: (data, error))
            }
        }
        if let error { throw error }
        return try #require(data)
    }
}
