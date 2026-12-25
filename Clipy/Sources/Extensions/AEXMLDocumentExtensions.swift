//
//  AEXMLDocumentExtensions.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Copyright © 2015-2026 Clipy Project.
//

import AEXML
import Foundation

extension AEXMLDocument {
    convenience init(contentsOf url: URL) throws {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer {
            if hasAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }
        try self.init(importing: Data(contentsOf: url))
    }

    convenience init(importing data: Data) throws {
        var options = AEXMLOptions()
        options.parserSettings.shouldTrimWhitespace = false
        self.init(options: options)

        do {
            try loadXML(data)
        } catch {
            guard let xml = String(data: data, encoding: .utf8) else { throw error }
            let sanitized = xml.removingInvalidXMLCharacterReferences()
                .removingInvalidXMLCharacters()
            guard sanitized != xml else { throw error }
            try loadXML(Data(sanitized.utf8))
        }
    }

    var sanitizedXMLData: Data {
        Data(xml.removingInvalidXMLCharacters().utf8)
    }
}

private extension String {
    func removingInvalidXMLCharacters() -> String {
        guard unicodeScalars.contains(where: \.isInvalidXMLCharacter) else { return self }
        return String(unicodeScalars.filter { !$0.isInvalidXMLCharacter })
    }

    func removingInvalidXMLCharacterReferences() -> String {
        let reference = #/&#(x?)([0-9a-fA-F]+);/#.matchingSemantics(.unicodeScalar)
        return replacing(reference) { match in
            let (original, prefix, digits) = match.output
            guard let value = UInt32(digits, radix: prefix.isEmpty ? 10 : 16),
                  let scalar = Unicode.Scalar(value) else { return original }
            return scalar.isInvalidXMLCharacter ? "" : original
        }
    }
}

private extension Unicode.Scalar {
    // XML 1.0, section 2.2 (https://www.w3.org/TR/xml/#charsets)
    var isInvalidXMLCharacter: Bool {
        switch value {
        case 0x00...0x08, 0x0B, 0x0C, 0x0E...0x1F, 0xFFFE, 0xFFFF: true
        default: false
        }
    }
}
