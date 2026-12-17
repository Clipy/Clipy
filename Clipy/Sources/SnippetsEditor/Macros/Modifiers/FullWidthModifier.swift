import Foundation

extension SnippetMacro.ModifierDefinition {
    static let fullWidth = Self("fullwidth", title: .SnippetsEditor.fullWidth) {
        $0.applyingTransform(.fullwidthToHalfwidth, reverse: true)
    }
}
