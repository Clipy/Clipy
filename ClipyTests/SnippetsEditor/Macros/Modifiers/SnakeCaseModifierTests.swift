import Testing
@testable import Clipy

struct SnakeCaseModifierTests {
    @Test
    func joinsLowercasedWordsWithUnderscores() throws {
        let template = SnippetMacro.Template("{{history:1|snakecase}}")
        let result = try template.expand(history: { _ in ["HTTPServer-ID"] })
        #expect(result.text == "http_server_id")
    }
}
