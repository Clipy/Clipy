import Foundation
import Testing
@testable import Clipy

struct TimestampMacroTests {
    @Test
    func generatedTextIsEvaluatedAgainOnEveryPaste() throws {
        let template = SnippetMacro.Template("{{timestamp}}")
        for time in [0, 1, 42] {
            let result = try template.expand(now: Date(timeIntervalSince1970: TimeInterval(time)))
            #expect(result.text == String(time))
        }
    }
}
