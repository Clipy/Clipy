import Foundation

enum SnippetMacro {
    /// All placeholders in one expansion share the same date, time zone and locale.
    struct Context {
        let now: Date
        let timeZone: TimeZone
        let locale: Locale
    }

    enum TextSource {
        case clipboard
        case history(Range<Int>)
    }
}
