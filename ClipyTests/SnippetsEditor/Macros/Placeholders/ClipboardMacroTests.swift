import Testing
@testable import Clipy

struct ClipboardMacroTests {
    @Test
    func clipboardIsReadOnceBeforeIndependentConversions() throws {
        var reads = 0
        let result = try SnippetMacro.Template("{{clipboard|trim|uppercase}}/{{clipboard}}").expand(clipboard: {
            reads += 1
            return " Word "
        })
        #expect(reads == 1)
        #expect(result.text == "WORD/ Word ")
    }
}
