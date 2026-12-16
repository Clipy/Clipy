import AEXML
import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// An XML file of text clipboard history.
///
/// Histories are written from newest to oldest, matching the order of the history menu:
///
/// ```xml
/// <histories>
///     <history>
///         <content>Copied text</content>
///     </history>
/// </histories>
/// ```
struct PasteboardHistoryXMLFile: Transferable {
    private enum Element: String {
        case histories
        case history
        case content
    }

    enum ImportError: Error, Equatable {
        case invalidDocument
    }

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .xml) { $0.data }
    }

    /// History contents, from newest to oldest.
    let contents: [String]

    init(contents: [String]) {
        self.contents = contents
    }
}

// MARK: - Import
extension PasteboardHistoryXMLFile {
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
        guard let document = try? AEXMLDocument(xml: data, options: options),
              document.root.name == Element.histories.rawValue else {
            throw ImportError.invalidDocument
        }
        contents = document.root.children
            .filter { $0.name == Element.history.rawValue }
            .compactMap { history in
                guard let content = history[Element.content.rawValue].value, !content.isEmpty else { return nil }
                return content
            }
    }
}

// MARK: - Export
extension PasteboardHistoryXMLFile {
    private var data: Data {
        let document = AEXMLDocument()
        let root = document.addChild(name: Element.histories.rawValue)
        contents.forEach { content in
            let historyElement = root.addChild(name: Element.history.rawValue)
            historyElement.addChild(name: Element.content.rawValue, value: content)
        }
        return Data(document.xml.utf8)
    }
}
