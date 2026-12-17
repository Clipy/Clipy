import Foundation
import Testing
@testable import Clipy

struct UUIDMacroTests {
    @Test
    func generatesDistinctUUIDs() throws {
        let values = try SnippetMacro.Template("{{uuid}} {{uuid}}").expand()
        let identifiers = values.text.split(separator: " ").compactMap { UUID(uuidString: String($0)) }
        #expect(Set(identifiers).count == 2)
    }
}
