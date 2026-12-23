//
//  DateTimeMacroTests.swift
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
import Testing
@testable import Clipy

struct DateTimeMacroTests {
    @Test
    func defaultsToMediumDateAndShortTime() throws {
        let now = Date(timeIntervalSince1970: 0)
        let locale = Locale(identifier: "en_US_POSIX")
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = .gmt
        formatter.dateStyle = .medium
        formatter.timeStyle = .short

        let result = try SnippetMacro.Template("{{datetime}}").expand(now: now, timeZone: .gmt, locale: locale)
        #expect(result.text == formatter.string(from: now))
    }

    @Test
    func offsetsUseTheSameReferenceTimeAcrossNewYear() throws {
        let template = SnippetMacro.Template("{{datetime-1h:yyyy-MM-dd HH:mm}} / {{date-1d:yyyyMMdd}} / {{time:HH:mm}}")
        let result = try template.expand(
            now: Date(timeIntervalSince1970: 0), timeZone: .gmt, locale: Locale(identifier: "en_US_POSIX")
        )
        #expect(result.text == "1969-12-31 23:00 / 19691231 / 00:00")
    }
}
