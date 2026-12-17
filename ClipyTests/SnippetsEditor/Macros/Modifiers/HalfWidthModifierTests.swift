import Testing
@testable import Clipy

struct HalfWidthModifierTests {
    @Test
    func convertsLettersDigitsSpacesAndPunctuation() throws {
        let template = SnippetMacro.Template("{{history:1|halfwidth}}")
        let result = try template.expand(history: { _ in ["Ｃｌｉｐｙ　１２３！"] })
        #expect(result.text == "Clipy 123!")
    }
}
