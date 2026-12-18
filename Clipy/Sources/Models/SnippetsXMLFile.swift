//
//  SnippetsXMLFile.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/14.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AEXML
import CoreTransferable
import Foundation
import UniformTypeIdentifiers

struct SnippetsXMLFile: Transferable {
    private enum Element: String {
        case folders
        case folder
        case snippets
        case snippet
        case title
        case content
    }
    struct XMLFolder: Equatable, Sendable {
        let title: String
        let snippets: [XMLSnippet]
    }
    struct XMLSnippet: Equatable, Sendable {
        let title: String
        let content: String
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .xml) { $0.data }
    }

    let folders: [XMLFolder]

    init(folderDetails: [SnippetFolderDetail]) {
        self.folders = folderDetails.map { detail in
            XMLFolder(
                title: detail.folder.title,
                snippets: detail.snippets.map { XMLSnippet(title: $0.title, content: $0.content) }
            )
        }
    }
}

// MARK: - Import
extension SnippetsXMLFile {
    init(contentsOf url: URL) throws {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer {
            if hasAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let data = try Data(contentsOf: url)
        var options = AEXMLOptions()
        options.parserSettings.shouldTrimWhitespace = false
        let document = try AEXMLDocument(xml: data, options: options)
        folders = document[Element.folders.rawValue]
            .children
            .map { folder in
                let title = folder[Element.title.rawValue].value ?? SnippetFolder.defaultTitle
                let snippets = folder[Element.snippets.rawValue][Element.snippet.rawValue]
                    .all?
                    .map { snippet in
                        XMLSnippet(
                            title: snippet[Element.title.rawValue].value ?? Snippet.defaultTitle,
                            content: snippet[Element.content.rawValue].value ?? ""
                        )
                    }
                return XMLFolder(title: title, snippets: snippets ?? [])
            }
    }
}

// MARK: - Export
extension SnippetsXMLFile {
    private var data: Data {
        let document = AEXMLDocument()
        let root = document.addChild(name: Element.folders.rawValue)
        folders.forEach { folder in
            let folderElement = root.addChild(name: Element.folder.rawValue)
            folderElement.addChild(name: Element.title.rawValue, value: folder.title)

            let snippetsElement = folderElement.addChild(name: Element.snippets.rawValue)
            folder.snippets
                .forEach { snippet in
                    let snippetElement = snippetsElement.addChild(name: Element.snippet.rawValue)
                    snippetElement.addChild(name: Element.title.rawValue, value: snippet.title)
                    snippetElement.addChild(name: Element.content.rawValue, value: snippet.content)
                }
        }
        return Data(document.xml.utf8)
    }
}
