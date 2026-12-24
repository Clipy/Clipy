//
//  PasteboardContentTests.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/05/28.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import DependenciesTestSupport
import Sharing
import Testing
@testable import Clipy

@MainActor
@Suite(.dependencies)
struct PasteboardContentTests {
    @Test
    func typesAreDerivedFromAssetsInOrder() throws {
        let content = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .rtf, data: Data("rtf".utf8)),
                    PasteboardContent.Asset(type: .string, data: Data("Hello".utf8)),
                    PasteboardContent.Asset(type: .pdf, data: Data("pdf".utf8))
                ]
            )
        )
        #expect(content.types == [.rtf, .string, .pdf])
    }

    @Test
    func assetsInitializerFailsForEmptyAssets() {
        #expect(PasteboardContent(assets: []) == nil)
    }

    @Test
    func pasteboardInitializerSortsAssetsByRequestedTypes() throws {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.clearContents() }

        let stringAsset = PasteboardContent.Asset(type: .string, data: Data("Hello".utf8))
        let firstPDFAsset = PasteboardContent.Asset(type: .pdf, data: Data("pdf1".utf8))
        let secondPDFAsset = PasteboardContent.Asset(type: .pdf, data: Data("pdf2".utf8))
        let copiedContent = try #require(
            PasteboardContent(
                assets: [
                    stringAsset,
                    firstPDFAsset,
                    secondPDFAsset
                ]
            )
        )
        #expect(copiedContent.writeObjects(to: pasteboard))

        let content = try #require(PasteboardContent(pasteboard: pasteboard, types: [.pdf, .string]))

        #expect(content.assets == [firstPDFAsset, secondPDFAsset, stringAsset])
    }

    @Test
    func pasteboardInitializerFallsBackToRootFilenames() throws {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.clearContents() }

        let stringAsset = PasteboardContent.Asset(type: .string, data: Data("Hello".utf8))
        let tiffData = try #require(NSImage.create(with: .blue, size: NSSize(width: 4, height: 4)).tiffRepresentation)
        let tiffAsset = PasteboardContent.Asset(type: .tiff, data: tiffData)
        let filenamesAsset = try deprecatedFilenamesAsset(["/tmp/file.txt"])
        let copiedContent = try #require(
            PasteboardContent(
                assets: [
                    stringAsset,
                    tiffAsset,
                    filenamesAsset
                ]
            )
        )
        #expect(copiedContent.writeObjects(to: pasteboard))

        let content = try #require(PasteboardContent(
            pasteboard: pasteboard,
            types: [.tiff, .deprecatedFilenames, .string]
        ))

        #expect(content.assets == [tiffAsset, filenamesAsset, stringAsset])
    }

    @Test
    func writeObjectsWritesAndRestoresPasteboardItemsAndRootFilenames() throws {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.clearContents() }

        let firstStringAsset = PasteboardContent.Asset(type: .string, data: Data("First".utf8))
        let firstPDFAsset = PasteboardContent.Asset(type: .pdf, data: Data("pdf1".utf8))
        let tiffData = try #require(NSImage.create(with: .blue, size: NSSize(width: 4, height: 4)).tiffRepresentation)
        let tiffAsset = PasteboardContent.Asset(type: .tiff, data: tiffData)
        let filenamesAsset = try deprecatedFilenamesAsset(["/tmp/first.txt", "/tmp/second.txt"])
        let secondStringAsset = PasteboardContent.Asset(type: .string, data: Data("Second".utf8))
        let secondPDFAsset = PasteboardContent.Asset(type: .pdf, data: Data("pdf2".utf8))
        let content = try #require(
            PasteboardContent(
                assets: [
                    firstStringAsset,
                    firstPDFAsset,
                    tiffAsset,
                    filenamesAsset,
                    secondStringAsset,
                    secondPDFAsset
                ]
            )
        )

        let items = content.pasteboardItems
        #expect(items.count == 2)
        #expect(items[0].types == [.string, .pdf, .tiff])
        #expect(items[1].types == [.string, .pdf])
        #expect(content.writeObjects(to: pasteboard))
        #expect(pasteboard.data(forType: .deprecatedFilenames) != nil)

        let restoredContent = try #require(PasteboardContent(
            pasteboard: pasteboard,
            types: [.string, .pdf, .deprecatedFilenames, .tiff]
        ))
        #expect(
            restoredContent.assets == [
                firstStringAsset,
                secondStringAsset,
                firstPDFAsset,
                secondPDFAsset,
                filenamesAsset,
                tiffAsset
            ]
        )
    }

    @Test
    func writeObjectsPreservesUniversalClipboardAndConcealedMarkers() throws {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.clearContents() }

        let stringAsset = PasteboardContent.Asset(type: .string, data: Data("Hello".utf8))
        let concealedAsset = PasteboardContent.Asset(type: .concealed, data: Data())
        let universalClipboardAsset = PasteboardContent.Asset(type: .universalClipboard, data: Data())
        let content = try #require(
            PasteboardContent(
                assets: [
                    stringAsset,
                    concealedAsset,
                    universalClipboardAsset
                ]
            )
        )

        #expect(content.writeObjects(to: pasteboard))

        #expect(pasteboard.types?.contains(.concealed) == true)
        #expect(pasteboard.types?.contains(.universalClipboard) == true)
        let restoredContent = try #require(
            PasteboardContent(
                pasteboard: pasteboard,
                types: [.string, .concealed, .universalClipboard]
            )
        )
        #expect(restoredContent.assets == [stringAsset, concealedAsset, universalClipboardAsset])
    }

    @Test
    func imageInitializerStoresTiffAsset() throws {
        let image = NSImage.create(with: .red, size: NSSize(width: 10, height: 10))
        let content = try #require(PasteboardContent(image: image))

        #expect(content.types == [.tiff])
        #expect(content.assets.count == 1)
        #expect(content.assets.first?.type == .tiff)
        #expect(content.assets.first?.data.isEmpty == false)
    }

    @Test
    func stringPropertiesUseModernAndDeprecatedStringData() throws {
        let modernContent = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .string, data: Data("Hello".utf8))
                ]
            )
        )
        let deprecatedContent = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .deprecatedString, data: Data("Legacy".utf8))
                ]
            )
        )
        let mixedContent = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .string, data: Data("Hello".utf8)),
                    PasteboardContent.Asset(type: .rtf, data: Data("rtf".utf8))
                ]
            )
        )
        let nonStringContent = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .pdf, data: Data("pdf".utf8))
                ]
            )
        )

        #expect(!modernContent.isBlankText)
        #expect(modernContent.stringValue == "Hello")
        #expect(!deprecatedContent.isBlankText)
        #expect(deprecatedContent.stringValue == "Legacy")
        #expect(!mixedContent.isBlankText)
        #expect(mixedContent.stringValue == "Hello")
        #expect(!nonStringContent.isBlankText)
        #expect(nonStringContent.stringValue == nil)
    }

    @Test
    func stringValueUsesURLWhenStringIsMissing() throws {
        let url = "https://example.com/"
        let content = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .URL, data: Data(url.utf8))
                ]
            )
        )

        #expect(content.stringValue == url)
    }

    @Test
    func stringValuePrefersStringOverURL() throws {
        let content = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .URL, data: Data("https://example.com/".utf8)),
                    PasteboardContent.Asset(type: .string, data: Data("Shared link title".utf8))
                ]
            )
        )

        #expect(content.stringValue == "Shared link title")
    }

    @Test(arguments: ["#ff0000", "  #f00\n", "ff0000", "123456", "decade", "rgb(255 0 0)", "oklch(0.627955 0.257683 29.2339)"])
    func colorCodeImageIsCreatedFromColorString(code: String) throws {
        let colorContent = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .string, data: Data(code.utf8))
                ]
            )
        )

        #expect(colorContent.colorCodeImage?.size == NSSize(width: 20, height: 20))
    }

    @Test(arguments: ["not a color", "ff0000", "123456", "decade", "tomato"])
    func colorCodeImageRejectsInvalidAndAmbiguousStringsWhenOptionsAreDisabled(code: String) throws {
        @Shared(.parsesColorCodesWithoutHash) var parsesColorCodesWithoutHash = false
        @Shared(.parsesCSSNamedColors) var parsesCSSNamedColors = false

        let invalidContent = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .string, data: Data(code.utf8))
                ]
            )
        )

        #expect(invalidContent.colorCodeImage == nil)
    }

    @Test
    func thumbnailImageIsCreatedFromStoredTiffData() {
        @Shared(.thumbnailWidth) var thumbnailWidth = 8
        @Shared(.thumbnailHeight) var thumbnailHeight = 6

        let image = NSImage.create(with: .blue, size: NSSize(width: 20, height: 10))
        let content = PasteboardContent(image: image)

        #expect(content?.thumbnailImage?.size == NSSize(width: 8, height: 4))
    }

    @Test
    func contentHashIsStableAndContentBased() throws {
        let content = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .string, data: Data("Hello".utf8)),
                    PasteboardContent.Asset(type: .rtf, data: Data("rtf".utf8))
                ]
            )
        )
        let equivalentContent = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .string, data: Data("Hello".utf8)),
                    PasteboardContent.Asset(type: .rtf, data: Data("rtf".utf8))
                ]
            )
        )
        let changedDataContent = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .string, data: Data("Hello!".utf8)),
                    PasteboardContent.Asset(type: .rtf, data: Data("rtf".utf8))
                ]
            )
        )
        let changedOrderContent = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .rtf, data: Data("rtf".utf8)),
                    PasteboardContent.Asset(type: .string, data: Data("Hello".utf8))
                ]
            )
        )

        #expect(content.hash == "4c6a4ba3cd6a6aad6a2c6620542b11c94edf2af3297611aeba21a86e79dbeb20")
        #expect(content.hash == equivalentContent.hash)
        #expect(content.hash != changedDataContent.hash)
        #expect(content.hash != changedOrderContent.hash)
    }
}

extension PasteboardContentTests {
    @Test(arguments: ["", " ", "\t\r\n", "\u{00a0}\u{3000}"])
    func emptyAndWhitespaceOnlyStringsAreBlank(string: String) throws {
        let modernContent = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .string, data: Data(string.utf8))
                ]
            )
        )
        let deprecatedContent = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .deprecatedString, data: Data(string.utf8))
                ]
            )
        )
        let mixedContent = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .string, data: Data(string.utf8)),
                    PasteboardContent.Asset(type: .concealed, data: Data())
                ]
            )
        )

        #expect(modernContent.isBlankText)
        #expect(deprecatedContent.isBlankText)
        #expect(mixedContent.isBlankText)
    }

    @Test
    func rtfAsPrimaryTypeUsesPlainTextForBlankCheck() throws {
        let content = try #require(PasteboardContent(assets: [
            .init(type: .rtf, data: Data(#"{\rtf1\par}"#.utf8)),
            .init(type: .string, data: Data("\n".utf8))
        ]))

        #expect(content.isBlankText)
    }

    @Test(arguments: [
        ("<br>", "\n", true),
        ("<p> \t</p>", " \t", true),
        ("<b>Hello</b>", "Hello", false),
        ("<b>Hello</b>", nil, false)
    ])
    func htmlAsPrimaryTypeUsesPlainTextForBlankCheck(html: String, text: String?, isBlank: Bool) throws {
        var assets = [PasteboardContent.Asset(type: .html, data: Data(html.utf8))]
        if let text {
            assets.append(PasteboardContent.Asset(type: .string, data: Data(text.utf8)))
        }
        let content = try #require(PasteboardContent(assets: assets))

        #expect(content.isBlankText == isBlank)
    }

    @Test(arguments: ["a", " text ", "\ntext\n"])
    func stringsContainingNonWhitespaceAreNotBlank(string: String) throws {
        let modernContent = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .string, data: Data(string.utf8))
                ]
            )
        )
        let deprecatedContent = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .deprecatedString, data: Data(string.utf8))
                ]
            )
        )
        let mixedContent = try #require(
            PasteboardContent(
                assets: [
                    PasteboardContent.Asset(type: .string, data: Data(string.utf8)),
                    PasteboardContent.Asset(type: .concealed, data: Data())
                ]
            )
        )

        #expect(!modernContent.isBlankText)
        #expect(!deprecatedContent.isBlankText)
        #expect(!mixedContent.isBlankText)
    }
}

private func deprecatedFilenamesAsset(_ filenames: [String]) throws -> PasteboardContent.Asset {
    PasteboardContent.Asset(
        type: .deprecatedFilenames,
        data: try PropertyListSerialization.data(
            fromPropertyList: filenames,
            format: .xml,
            options: 0
        )
    )
}
