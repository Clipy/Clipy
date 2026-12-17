import Foundation

extension SnippetMacro.ModifierDefinition {
    static let uppercase = Self("uppercase", title: .SnippetsEditor.uppercase) {
        $0.uppercased()
    }
}
