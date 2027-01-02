//
//  AppStorageValues.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/08/09.
//
//  Copyright © 2015-2026 Clipy Project.
//

import Foundation
import Magnet
import Sharing

extension SharedKey where Self == AppStorageKey<Bool>.Default {
    static var isLaunchAtLogin: Self {
        Self[.appStorage(AppStorageKeys.loginItem.rawValue), default: false]
    }

    static var suppressesLoginItemAlert: Self {
        Self[.appStorage(AppStorageKeys.suppressAlertForLoginItem.rawValue), default: false]
    }

    static var pastesAutomatically: Self {
        Self[.appStorage(AppStorageKeys.inputPasteCommand.rawValue), default: true]
    }

    static var excludesSnippetsFromHistory: Self {
        Self[.appStorage(AppStorageKeys.excludesSnippetsFromHistory.rawValue), default: false]
    }

    static var reordersClipsAfterPasting: Self {
        Self[.appStorage(AppStorageKeys.reorderClipsAfterPasting.rawValue), default: true]
    }

    static var collectsCrashReports: Self {
        Self[.appStorage(AppStorageKeys.collectCrashReport.rawValue), default: true]
    }

    static var startsMenuItemTitlesAtZero: Self {
        Self[.appStorage(AppStorageKeys.menuItemsTitleStartWithZero.rawValue), default: false]
    }

    static var showsClearHistoryAlert: Self {
        Self[.appStorage(AppStorageKeys.showAlertBeforeClearHistory.rawValue), default: true]
    }

    static var clearsHistoryOnQuit: Self {
        Self[.appStorage(AppStorageKeys.clearsHistoryOnQuit.rawValue), default: false]
    }

    static var clearsHistoryPeriodically: Self {
        Self[.appStorage(AppStorageKeys.clearsHistoryPeriodically.rawValue), default: false]
    }

    static var showsClearHistoryMenuItem: Self {
        Self[.appStorage(AppStorageKeys.addClearHistoryMenuItem.rawValue), default: true]
    }

    static var showsSnippetsAboveHistory: Self {
        Self[.appStorage(AppStorageKeys.showsSnippetsAboveHistory.rawValue), default: false]
    }

    static var highlightsFirstItemOnPopUp: Self {
        Self[.appStorage(AppStorageKeys.highlightsFirstItemOnPopUp.rawValue), default: true]
    }

    static var showsSearchBar: Self {
        Self[.appStorage(AppStorageKeys.showsSearchBar.rawValue), default: false]
    }

    static var marksMenuItemsWithNumbers: Self {
        Self[.appStorage(AppStorageKeys.menuItemsAreMarkedWithNumbers.rawValue), default: true]
    }

    static var showsToolTipsOnMenuItems: Self {
        Self[.appStorage(AppStorageKeys.showToolTipOnMenuItem.rawValue), default: true]
    }

    static var showsImagesInMenu: Self {
        Self[.appStorage(AppStorageKeys.showImageInTheMenu.rawValue), default: true]
    }

    static var addsNumericKeyEquivalents: Self {
        Self[.appStorage(AppStorageKeys.addNumericKeyEquivalents.rawValue), default: false]
    }

    static var overwritesDuplicateHistory: Self {
        Self[.appStorage(AppStorageKeys.overwriteSameHistory.rawValue), default: true]
    }

    static var allowsDuplicateHistory: Self {
        Self[.appStorage(AppStorageKeys.copySameHistory.rawValue), default: true]
    }

    static var showsColorPreviewInMenu: Self {
        Self[.appStorage(AppStorageKeys.showColorPreviewInTheMenu.rawValue), default: true]
    }

    static var parsesColorCodesWithoutHash: Self {
        Self[.appStorage(AppStorageKeys.parsesColorCodesWithoutHash.rawValue), default: true]
    }

    static var parsesCSSNamedColors: Self {
        Self[.appStorage(AppStorageKeys.parsesCSSNamedColors.rawValue), default: false]
    }

    static var ignoresConcealedPasteboardTypes: Self {
        Self[.appStorage(AppStorageKeys.ignoreConcealedPasteboardType.rawValue), default: false]
    }

    static var ignoresUniversalClipboard: Self {
        Self[.appStorage(AppStorageKeys.ignoresUniversalClipboard.rawValue), default: false]
    }

    static var pastesPlainTextWithModifier: Self {
        Self[.appStorage(AppStorageKeys.pastePlainText.rawValue), default: true]
    }

    static var deletesHistoryWithModifier: Self {
        Self[.appStorage(AppStorageKeys.deleteHistory.rawValue), default: false]
    }

    static var pastesAndDeletesHistoryWithModifier: Self {
        Self[.appStorage(AppStorageKeys.pasteAndDeleteHistory.rawValue), default: false]
    }

    static var observesScreenshots: Self {
        Self[.appStorage(AppStorageKeys.observerScreenshot.rawValue), default: false]
    }
}

extension SharedKey where Self == AppStorageKey<String>.Default {
    static var snippetExportDirectoryPath: Self {
        Self[.appStorage(AppStorageKeys.snippetExportDirectoryPath.rawValue), default: ""]
    }
}

extension SharedKey where Self == AppStorageKey<Int>.Default {
    static var searchSettingsViewCount: Self {
        Self[.appStorage(AppStorageKeys.searchSettingsViewCount.rawValue), default: 0]
    }

    static var maximumHistoryCount: Self {
        Self[.appStorage(AppStorageKeys.maxHistorySize.rawValue), default: 30]
    }

    static var statusItemDisplayMode: Self {
        Self[.appStorage(AppStorageKeys.showStatusItem.rawValue), default: 1]
    }

    static var menuIconSize: Self {
        Self[.appStorage(AppStorageKeys.menuIconSize.rawValue), default: 16]
    }

    static var maximumMenuItemTitleLength: Self {
        Self[.appStorage(AppStorageKeys.maxMenuItemTitleLength.rawValue), default: 20]
    }

    static var inlineMenuItemLimit: Self {
        Self[.appStorage(AppStorageKeys.numberOfItemsPlaceInline.rawValue), default: 0]
    }

    static var folderMenuItemLimit: Self {
        Self[.appStorage(AppStorageKeys.numberOfItemsPlaceInsideFolder.rawValue), default: 10]
    }

    static var maximumToolTipLength: Self {
        Self[.appStorage(AppStorageKeys.maxLengthOfToolTip.rawValue), default: 200]
    }

    static var thumbnailWidth: Self {
        Self[.appStorage(AppStorageKeys.thumbnailWidth.rawValue), default: 100]
    }

    static var thumbnailHeight: Self {
        Self[.appStorage(AppStorageKeys.thumbnailHeight.rawValue), default: 32]
    }

    static var plainTextPasteModifier: Self {
        Self[.appStorage(AppStorageKeys.pastePlainTextModifier.rawValue), default: 0]
    }

    static var historyDeletionModifier: Self {
        Self[.appStorage(AppStorageKeys.deleteHistoryModifier.rawValue), default: 0]
    }

    static var pasteAndDeleteHistoryModifier: Self {
        Self[.appStorage(AppStorageKeys.pasteAndDeleteHistoryModifier.rawValue), default: 0]
    }
}

extension SharedKey where Self == AppStorageKey<PasteboardTypeSettings>.Default {
    static var pasteboardTypeSettings: Self {
        Self[
            .appStorage(AppStorageKeys.pasteboardTypeSettings.rawValue),
            default: PasteboardTypeSettings()
        ]
    }
}

extension SharedKey where Self == AppStorageKey<HistoryClearInterval>.Default {
    static var historyClearInterval: Self {
        Self[.appStorage(AppStorageKeys.historyClearInterval.rawValue), default: .oneHour]
    }
}

extension SharedKey where Self == AppStorageKey<Appearance>.Default {
    static var appearance: Self {
        Self[.appStorage(AppStorageKeys.appearance.rawValue), default: .system]
    }
}

extension SharedKey where Self == AppStorageKey<KeyCombo?>.Default {
    static var mainKeyCombo: Self {
        Self[
            .appStorage(AppStorageKeys.mainKeyCombo.rawValue),
            // ⌘ + Shift + V
            default: KeyCombo(QWERTYKeyCode: 9, carbonModifiers: 768)
        ]
    }

    static var historyKeyCombo: Self {
        Self[
            .appStorage(AppStorageKeys.historyKeyCombo.rawValue),
            // ⌘ + Control + V
            default: KeyCombo(QWERTYKeyCode: 9, carbonModifiers: 4352)
        ]
    }

    static var snippetKeyCombo: Self {
        Self[
            .appStorage(AppStorageKeys.snippetKeyCombo.rawValue),
            // ⌘ + Shift + B
            default: KeyCombo(QWERTYKeyCode: 11, carbonModifiers: 768)
        ]
    }

    static var editSnippetsKeyCombo: Self {
        Self[.appStorage(AppStorageKeys.editSnippetsKeyCombo.rawValue), default: nil]
    }

    static var clearHistoryKeyCombo: Self {
        Self[.appStorage(AppStorageKeys.clearHistoryKeyCombo.rawValue), default: nil]
    }
}

extension SharedKey where Self == AppStorageKey<KeyCombo>.Default {
    static var settingsKeyCombo: Self {
        Self[
            .appStorage(AppStorageKeys.settingsKeyCombo.rawValue),
            default: KeyCombo(key: .v, cocoaModifiers: [.control, .option, .shift, .command])
        ]
    }
}

extension SharedKey where Self == AppStorageKey<[String: KeyCombo]>.Default {
    static var folderKeyCombos: Self {
        Self[.appStorage(AppStorageKeys.folderKeyCombos.rawValue), default: [:]]
    }
}

extension SharedKey where Self == AppStorageKey<[ApplicationInformation]>.Default {
    static var excludedApplications: Self {
        Self[.appStorage(AppStorageKeys.excludedApplications.rawValue), default: []]
    }
}

extension KeyCombo: @retroactive @unchecked Sendable {}
