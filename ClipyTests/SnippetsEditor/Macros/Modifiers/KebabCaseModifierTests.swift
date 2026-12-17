import Testing
@testable import Clipy

struct KebabCaseModifierTests {
    @Test
    func joinsLowercasedWordsWithHyphens() throws {
        let template = SnippetMacro.Template("{{history:1|kebabcase}}")
        let result = try template.expand(history: { _ in ["helloWorld again"] })
        #expect(result.text == "hello-world-again")
    }
}
