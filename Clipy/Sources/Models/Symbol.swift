//
//  Symbol.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/14.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit

enum Symbol: String, CaseIterable {
    case appDashed = "app.dashed"
    case arrowTriangle2Circlepath = "arrow.triangle.2.circlepath"
    case checkmarkCircle = "checkmark.circle"
    case chevronLeftForwardslashChevronRight = "chevron.left.forwardslash.chevron.right"
    case chevronLeftSlashChevronRightBadgeCloud = "chevron.left.forwardslash.chevron.right.badge.cloud"
    case cupAndSaucer = "cup.and.saucer"
    case doc
    case docBadgeCloud = "doc.badge.cloud"
    case docOnClipboard = "doc.on.clipboard"
    case docText = "doc.text"
    case docTextBadgeCloud = "doc.text.badge.cloud"
    case fileMenuAndSelection = "filemenu.and.selection"
    case folder
    case folderBadgePlus = "folder.badge.plus"
    case gearshape
    case keyboard
    case link
    case linkBadgeCloud = "link.badge.cloud"
    case magnifyingglass
    case minus
    case nosign
    case photo
    case photoBadgeCloud = "photo.badge.cloud"
    case plus
    case squareAndArrowDown = "square.and.arrow.down"
    case squareAndArrowUp = "square.and.arrow.up"
    case testTube2 = "testtube.2"
    case textAlignLeft = "text.alignleft"
    case textAlignLeftBadgeCloud = "text.alignleft.badge.cloud"
    case textBadgePlus = "text.badge.plus"
    case textQuote = "text.quote"
    case trash
    case xmarkCircleFill = "xmark.circle.fill"

    var image: NSImage? {
        switch self {
        case .chevronLeftSlashChevronRightBadgeCloud, .docBadgeCloud, .docTextBadgeCloud,
             .linkBadgeCloud, .photoBadgeCloud, .textAlignLeftBadgeCloud:
            NSImage(named: rawValue)
        default:
            NSImage(systemSymbolName: rawValue, accessibilityDescription: nil)
        }
    }
}
