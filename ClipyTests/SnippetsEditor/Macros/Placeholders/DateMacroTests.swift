//
//  DateMacroTests.swift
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

struct DateMacroTests {
    @Test
    func defaultsToMediumDate() throws {
        let now = Date(timeIntervalSince1970: 0)
        let locale = Locale(identifier: "en_US_POSIX")
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = .gmt
        formatter.dateStyle = .medium

        let result = try SnippetMacro.Template("{{date}}").expand(now: now, timeZone: .gmt, locale: locale)
        #expect(result.text == formatter.string(from: now))
    }

    @Test
    func relativeDaysUseCalendarArithmetic() throws {
        let zone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let now = try #require(ISO8601DateFormatter().date(from: "2024-03-09T20:00:00Z"))
        let result = try SnippetMacro.Template(
            "{{date+1d:MM-dd HH:mm}} {{date-1M:MM-dd}} {{date+1y:yyyy}}"
        ).expand(
            now: now, timeZone: zone, locale: Locale(identifier: "en_US_POSIX")
        )
        #expect(result.text == "03-10 12:00 02-09 2025")
    }

    @Test
    func weekAndMonthEndHandleLeapYears() throws {
        let zone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        let friday = try #require(ISO8601DateFormatter().date(from: "2024-02-23T03:00:00Z"))
        let result = try SnippetMacro.Template(
            "{{date+1w:yyyy-MM-dd}} {{date:endOfMonth:yyyy-MM-dd}}"
        ).expand(
            now: friday, timeZone: zone, locale: Locale(identifier: "en_US_POSIX")
        )
        #expect(result.text == "2024-03-01 2024-02-29")
    }

    @Test
    func rejectsOffsetsWithMoreThanFourDigits() throws {
        let template = "{{date+10000d}}"
        let result = try SnippetMacro.Template(template).expand()
        #expect(result.text == template)
        #expect(result.cursor == nil)
    }
}
