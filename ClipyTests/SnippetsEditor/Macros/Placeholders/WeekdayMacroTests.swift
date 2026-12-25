//
//  WeekdayMacroTests.swift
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

struct WeekdayMacroTests {
    @Test(arguments: [("en_GB", "Europe/London", "Thursday"), ("en_US_POSIX", "America/Los_Angeles", "Wednesday")])
    func formatsEnglishWeekdaysInTheExpansionTimeZone(locale: String, zone: String, expected: String) throws {
        let timeZone = try #require(TimeZone(identifier: zone))
        let result = try SnippetMacro.Template("{{weekday}}").expand(
            now: Date(timeIntervalSince1970: 0), timeZone: timeZone, locale: Locale(identifier: locale)
        )
        #expect(result.text == expected)
    }
}
