//
//  TimestampMacro.swift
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
    static let timestamp = Self("timestamp", title: .SnippetsEditor.unixTimestamp, placeholder: .text { context in
        String(Int(context.now.timeIntervalSince1970.rounded(.down)))
    })
}
