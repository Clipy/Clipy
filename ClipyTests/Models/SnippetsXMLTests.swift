//
//  SnippetsXMLTests.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/14.
//
//  Copyright © 2015-2026 Clipy Project.
//

import CoreTransferable
import Foundation
import Testing
import UniformTypeIdentifiers
@testable import Clipy

struct SnippetsXMLTests {
    @Test
    func importsXML() throws {
        let content = "  first <tag> & \"quote\"\n\tsecond line\n  "
        let xml = """
        <folders>
            <folder>
                <title>Work &amp; Personal</title>
                <snippets>
                    <snippet>
                        <title>Snippet &lt;1&gt;</title>
                        <content>  first &lt;tag&gt; &amp; "quote"\n\tsecond line\n  </content>
                    </snippet>
                </snippets>
            </folder>
            <folder>
                <title>Empty</title>
                <snippets/>
            </folder>
        </folders>
        """

        let file = try readXML(Data(xml.utf8))
        #expect(file.folders == [
            .init(title: "Work & Personal", snippets: [.init(title: "Snippet <1>", content: content)]),
            .init(title: "Empty", snippets: [])
        ])
    }

    @Test
    func missingTitlesUseModelDefaults() throws {
        let xml = """
        <folders>
            <folder>
                <snippets>
                    <snippet>
                        <content>Body</content>
                    </snippet>
                </snippets>
            </folder>
        </folders>
        """

        let file = try readXML(Data(xml.utf8))
        let folder = try #require(file.folders.first)
        #expect(folder.title == SnippetFolder.defaultTitle)
        #expect(folder.snippets.first?.title == Snippet.defaultTitle)
        #expect(folder.snippets.first?.content == "Body")
    }

    @Test
    func exportedXMLPreservesTitlesContentsAndOrderWhenImported() async throws {
        let content = "  <tag attr=\"value\"> & 📝\n\tsecond line {{date}} {{history:2|trim}}\n  "
        let folder = SnippetFolder(id: .init(rawValue: UUID()), title: "Folder & <1>", index: 0, isEnabled: true)
        let empty = SnippetFolder(id: .init(rawValue: UUID()), title: "Empty folder", index: 1, isEnabled: true)
        let exportFile = SnippetsXMLFile(
            folderDetails: [
                .init(
                    folder: folder,
                    snippets: [
                        .init(
                            id: .init(rawValue: UUID()),
                            folderID: folder.id,
                            title: "Snippet \"1\"",
                            content: content,
                            index: 0,
                            isEnabled: true
                        ),
                        .init(
                            id: .init(rawValue: UUID()),
                            folderID: folder.id,
                            title: "Empty content",
                            content: "",
                            index: 1,
                            isEnabled: true
                        )
                    ]
                ),
                .init(folder: empty, snippets: [])
            ]
        )

        let provider = NSItemProvider()
        provider.register(exportFile)
        let (data, error) = await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(for: .xml) { data, error in
                continuation.resume(returning: (data, error))
            }
        }
        if let error { throw error }
        let imported = try readXML(#require(data))
        #expect(imported.folders == [
            .init(
                title: folder.title,
                snippets: [
                    .init(title: "Snippet \"1\"", content: content),
                    .init(title: "Empty content", content: "")
                ]
            ),
            .init(title: empty.title, snippets: [])
        ])
    }

    private func readXML(_ data: Data) throws -> SnippetsXMLFile {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).xml")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        return try SnippetsXMLFile(contentsOf: url)
    }
}
