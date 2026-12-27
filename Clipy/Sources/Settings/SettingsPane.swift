//
//  SettingsPane.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/09/16.
//
//  Copyright © 2015-2026 Clipy Project.
//

import Settings
import SwiftUI

enum SettingsPane: String, CaseIterable {
    case general
    case menu
    case clipboardType
    case excludedApplications
    case shortcuts
    case updates
    case beta
    case donate

    var title: String {
        switch self {
        case .general:
            String(localized: .Settings.general)
        case .menu:
            String(localized: .Settings.menu)
        case .clipboardType:
            String(localized: .Settings.paneType)
        case .excludedApplications:
            String(localized: .Settings.exclude)
        case .shortcuts:
            String(localized: .Settings.shortcuts)
        case .updates:
            String(localized: .Settings.updates)
        case .beta:
            String(localized: .Settings.beta)
        case .donate:
            String(localized: .Settings.donate)
        }
    }

    private var symbol: Symbol {
        switch self {
        case .general:
            .gearshape
        case .menu:
            .fileMenuAndSelection
        case .clipboardType:
            .docOnClipboard
        case .excludedApplications:
            .nosign
        case .shortcuts:
            .keyboard
        case .updates:
            .arrowTriangle2Circlepath
        case .beta:
            .testTube2
        case .donate:
            .cupAndSaucer
        }
    }

    @MainActor
    func asPanelConvertible() -> some SettingsPaneConvertible {
        Settings.Pane(
            identifier: Settings.PaneIdentifier(rawValue),
            title: title,
            toolbarIcon: NSImage(systemSymbolName: symbol.rawValue, accessibilityDescription: title)!
        ) {
            SettingsScrollView {
                content
            }
        }
    }

    @MainActor
    @ViewBuilder
    private var content: some View {
        switch self {
        case .general:
            GeneralSettingsView()
        case .menu:
            MenuSettingsView()
        case .clipboardType:
            ClipboardTypeSettingsView()
        case .excludedApplications:
            ExcludedApplicationsSettingsView()
        case .shortcuts:
            ShortcutSettingsView()
        case .updates:
            UpdateSettingsView()
        case .beta:
            BetaSettingsView()
        case .donate:
            DonationSettingsView()
        }
    }
}
