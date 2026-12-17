import Testing
@testable import Clipy

struct FullWidthModifierTests {
    @Test
    func convertsLettersDigitsSpacesAndPunctuation() throws {
        let template = SnippetMacro.Template("{{history:1|fullwidth}}")
        let result = try template.expand(history: { _ in ["Clipy 123!"] })
        #expect(result.text == "Ｃｌｉｐｙ　１２３！")
    }
}
