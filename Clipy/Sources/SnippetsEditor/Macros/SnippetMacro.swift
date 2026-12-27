//
//  SnippetMacro.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/17.
//
//  Copyright © 2015-2026 Clipy Project.
//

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
