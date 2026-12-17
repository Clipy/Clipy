import Foundation

extension SnippetMacro.ModifierDefinition {
    static let halfWidth = Self("halfwidth", title: .SnippetsEditor.halfWidth) {
        $0.applyingTransform(.fullwidthToHalfwidth, reverse: false)
    }
}
