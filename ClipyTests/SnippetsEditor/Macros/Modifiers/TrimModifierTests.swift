import Testing
@testable import Clipy

struct TrimModifierTests {
    @Test
    func removesOnlySurroundingWhitespaceAndNewlines() throws {
        let template = SnippetMacro.Template("{{history:1|trim}}")
        let result = try template.expand(history: { _ in [" \tClipy  Test\n "] })
        #expect(result.text == "Clipy  Test")
    }
}
