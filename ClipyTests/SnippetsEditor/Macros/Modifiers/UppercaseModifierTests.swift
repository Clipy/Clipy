import Testing
@testable import Clipy

struct UppercaseModifierTests {
    @Test
    func uppercasesLettersAndKeepsOtherCharacters() throws {
        let template = SnippetMacro.Template("{{history:1|uppercase}}")
        let result = try template.expand(history: { _ in ["ClipY 123!"] })
        #expect(result.text == "CLIPY 123!")
    }
}
