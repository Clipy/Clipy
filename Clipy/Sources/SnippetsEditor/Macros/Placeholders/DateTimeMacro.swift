//
//  DateTimeMacro.swift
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
    static let dateTime = formattedDate("datetime", examples: [.init(.SnippetsEditor.dateAndTime, "datetime")]) { formatter in
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
    }
}
