//
//  TimeMacroTests.swift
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

struct TimeMacroTests {
    @Test
    func defaultsToShortTime() throws {
        let now = Date(timeIntervalSince1970: 0)
        let locale = Locale(identifier: "en_US_POSIX")
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = .gmt
        formatter.timeStyle = .short

        let result = try SnippetMacro.Template("{{time}}").expand(now: now, timeZone: .gmt, locale: locale)
        #expect(result.text == formatter.string(from: now))
    }

    @Test
    func appliesHourAndMinuteOffsets() throws {
        let zone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let now = try #require(ISO8601DateFormatter().date(from: "2024-03-09T20:00:00Z"))
        let result = try SnippetMacro.Template("{{time-1h:HH:mm}} {{time+30m:HH:mm}}").expand(
            now: now, timeZone: zone, locale: Locale(identifier: "en_US_POSIX")
        )
        #expect(result.text == "11:00 12:30")
    }
}
