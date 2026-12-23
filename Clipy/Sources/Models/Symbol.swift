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
    case calendar
    case characterCursorIbeam = "character.cursor.ibeam"
    case checkmarkCircle = "checkmark.circle"
    case chevronLeftForwardslashChevronRight = "chevron.left.forwardslash.chevron.right"
    case chevronLeftSlashChevronRightBadgeCloud = "chevron.left.forwardslash.chevron.right.badge.cloud"
    case chevronLeftSlashChevronRightBadgePin = "chevron.left.forwardslash.chevron.right.badge.pin"
    case cloudFill = "cloud.fill"
    case cupAndSaucer = "cup.and.saucer"
    case doc
    case docBadgeCloud = "doc.badge.cloud"
    case docBadgePin = "doc.badge.pin"
    case docOnClipboard = "doc.on.clipboard"
    case docText = "doc.text"
    case docTextBadgeCloud = "doc.text.badge.cloud"
    case docTextBadgePin = "doc.text.badge.pin"
    case fileMenuAndSelection = "filemenu.and.selection"
    case folder
    case folderBadgePlus = "folder.badge.plus"
    case gearshape
    case keyboard
    case link
    case linkBadgeCloud = "link.badge.cloud"
    case linkBadgePin = "link.badge.pin"
    case magnifyingglass
    case minus
    case nosign
    case number
    case photo
    case photoBadgeCloud = "photo.badge.cloud"
    case photoBadgePin = "photo.badge.pin"
    case pinFill = "pin.fill"
    case plus
    case plusCircle = "plus.circle"
    case plusSquareOnSquare = "plus.square.on.square"
    case squareAndArrowDown = "square.and.arrow.down"
    case squareAndArrowUp = "square.and.arrow.up"
    case squareGrid2x2 = "square.grid.2x2"
    case testTube2 = "testtube.2"
    case textAlignLeft = "text.alignleft"
    case textAlignLeftBadgeCloud = "text.alignleft.badge.cloud"
    case textAlignLeftBadgePin = "text.alignleft.badge.pin"
    case textBadgePlus = "text.badge.plus"
    case textformat
    case textQuote = "text.quote"
    case thumbnailCloud = "thumbnail.cloud"
    case thumbnailPin = "thumbnail.pin"
    case trash
    case xmarkCircleFill = "xmark.circle.fill"

    var image: NSImage? {
        switch self {
        case .chevronLeftSlashChevronRightBadgeCloud, .docBadgeCloud, .docTextBadgeCloud,
             .linkBadgeCloud, .photoBadgeCloud, .textAlignLeftBadgeCloud,
             .chevronLeftSlashChevronRightBadgePin, .docBadgePin, .docTextBadgePin,
             .linkBadgePin, .photoBadgePin, .textAlignLeftBadgePin,
             .thumbnailCloud, .thumbnailPin:
            NSImage(named: rawValue)
        default:
            NSImage(systemSymbolName: rawValue, accessibilityDescription: nil)
        }
    }
}
