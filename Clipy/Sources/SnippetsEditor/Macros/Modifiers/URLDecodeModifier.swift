import Foundation

extension SnippetMacro.ModifierDefinition {
    static let urlDecode = Self("urldecode", title: .SnippetsEditor.decodeUrl) {
        $0.removingPercentEncoding
    }
}
