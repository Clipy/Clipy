import Testing
@testable import Clipy

struct CamelCaseModifierTests {
    @Test
    func capitalizesAllWordsExceptTheFirst() throws {
        let template = SnippetMacro.Template("{{history:1|camelcase}}")
        let result = try template.expand(history: { _ in ["HTTP server_ID"] })
        #expect(result.text == "httpServerId")
    }
}
