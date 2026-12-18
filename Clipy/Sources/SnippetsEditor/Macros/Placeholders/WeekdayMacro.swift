//
//  WeekdayMacro.swift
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

extension SnippetMacro.PlaceholderDefinition {
    static let weekday = formattedDate("weekday", examples: [.init(.SnippetsEditor.weekday, "weekday")]) { formatter in
        formatter.dateFormat = "EEEE"
    }
}
