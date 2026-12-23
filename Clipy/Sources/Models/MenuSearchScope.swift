//
//  MenuSearchScope.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/11/17.
//
//  Copyright © 2015-2026 Clipy Project.
//

enum MenuSearchScope: Equatable, Sendable {
    case menu(MenuType)
    case snippetFolder(SnippetFolder.ID)
}
