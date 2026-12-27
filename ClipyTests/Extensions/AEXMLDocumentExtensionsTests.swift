//
//  AEXMLDocumentExtensionsTests.swift
//
//  ClipyTests
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2026 Clipy Project.
//

import AEXML
import Foundation
import Testing
@testable import Clipy

struct AEXMLDocumentExtensionsTests {
    @Test(arguments: [String.Encoding.utf8, .utf16])
    func importsTextWithoutTrimmingWhitespace(_ encoding: String.Encoding) throws {
        let xml = "<content>  A\tB\nC&#13;D &amp; 👩‍💻  </content>"
        let document = try AEXMLDocument(importing: #require(xml.data(using: encoding)))
        #expect(document.root.value == "  A\tB\nC\rD & 👩‍💻  ")
    }

    @Test
    func removesInvalidXMLCharactersAndReferencesWhenRetryingImport() throws {
        let xml = """
        <histories>
            <history><content>A\u{0}B\u{08}C\u{0B}\tD\u{0C}\nE\u{0E}&#13;F\u{1F}</content></history>
            <history><content>  A&#8;B&#x1B;C&#x9;&amp;#27;  </content></history>
        </histories>
        """
        let document = try AEXMLDocument(importing: Data(xml.utf8))
        #expect(document.root.children.map { $0["content"].value } == ["ABC\tD\nE\rF", "  ABC\t&#27;  "])
    }

    @Test
    func malformedXMLStillFailsAfterRemovingControlCharacters() {
        let xml = "<root><content>Bad\u{0}</root>"
        #expect(throws: (any Error).self) { try AEXMLDocument(importing: Data(xml.utf8)) }
    }

    @Test
    func exportsParseableXMLWithoutChangingTheDocument() throws {
        let document = AEXMLDocument()
        let text = "A\u{0}B\u{FFFE}C\u{FFFF}D\t&#27; 👩‍💻"
        document.addChild(name: "content", value: text, attributes: ["title": "A\u{1B}B"])

        let exported = try AEXMLDocument(xml: document.sanitizedXMLData)
        #expect(exported.root.value == "ABCD\t&#27; 👩‍💻")
        #expect(exported.root.attributes["title"] == "AB")
        #expect(document.root.value == text)
    }
}
