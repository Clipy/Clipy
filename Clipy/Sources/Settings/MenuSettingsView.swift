//
//  MenuSettingsView.swift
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
import Sharing
import SwiftUI

struct MenuSettingsView: View {
    @Shared(.menuFontSize)
    private var menuFontSize
    @Shared(.inlineMenuItemLimit)
    private var inlineMenuItemLimit
    @Shared(.folderMenuItemLimit)
    private var folderMenuItemLimit
    @Shared(.maximumMenuItemTitleLength)
    private var maximumMenuItemTitleLength
    @Shared(.allowsDuplicateHistory)
    private var allowsDuplicateHistory
    @Shared(.overwritesDuplicateHistory)
    private var overwritesDuplicateHistory
    @Shared(.excludesSnippetsFromHistory)
    private var excludesSnippetsFromHistory
    @Shared(.marksMenuItemsWithNumbers)
    private var marksMenuItemsWithNumbers
    @Shared(.startsMenuItemTitlesAtZero)
    private var startsMenuItemTitlesAtZero
    @Shared(.addsNumericKeyEquivalents)
    private var addsNumericKeyEquivalents
    @Shared(.showsSnippetsAboveHistory)
    private var showsSnippetsAboveHistory
    @Shared(.highlightsFirstItemOnPopUp)
    private var highlightsFirstItemOnPopUp
    @Shared(.showsSearchBar)
    private var showsSearchBar
    @Shared(.searchSettingsViewCount)
    private var searchSettingsViewCount
    @Shared(.showsClearHistoryMenuItem)
    private var showsClearHistoryMenuItem
    @Shared(.showsClearHistoryAlert)
    private var showsClearHistoryAlert
    @Shared(.showsToolTipsOnMenuItems)
    private var showsToolTipsOnMenuItems
    @Shared(.maximumToolTipLength)
    private var maximumToolTipLength
    @Shared(.showsImagesInMenu)
    private var showsImagesInMenu
    @Shared(.thumbnailWidth)
    private var thumbnailWidth
    @Shared(.thumbnailHeight)
    private var thumbnailHeight
    @Shared(.showsColorPreviewInMenu)
    private var showsColorPreviewInMenu
    @Shared(.parsesColorCodesWithoutHash)
    private var parsesColorCodesWithoutHash
    @Shared(.parsesCSSNamedColors)
    private var parsesCSSNamedColors

    var body: some View {
        SettingsGrid {
            SettingsSection(title: .Settings.menuFontSize) {
                Picker(.Settings.menuFontSize, selection: Binding($menuFontSize)) {
                    Text(.Settings.followSystem).tag(MenuFontSize.system)
                    Divider()
                    ForEach(MenuFontSize.allCases.filter { $0 != .system }, id: \.self) { size in
                        Text(verbatim: "\(size.rawValue.formatted()) pt").tag(size)
                    }
                }
                .labelsHidden()
                .fixedSize(horizontal: true, vertical: false)
            }

            SettingsSection(title: .Settings.historyItemsShownAtTheTopLevel) {
                SettingsNumberField(
                    value: Binding($inlineMenuItemLimit),
                    in: 0...100
                )
                Text(.Settings.additionalHistoryIsGroupedIntoFoldersSetTo0ToGroupAllHistoryIntoFolders)
                    .settingDescription()
            }

            SettingsSection(title: .Settings.itemsPerFolder) {
                SettingsNumberField(
                    value: Binding($folderMenuItemLimit),
                    in: 1...100
                )
            }

            SettingsSection(title: .Settings.maximumDisplayedTextLength, bottomDivider: true) {
                SettingsNumberField(
                    value: Binding($maximumMenuItemTitleLength),
                    in: 1...1000,
                    unit: .Settings.characters
                )
            }

            SettingsSection(title: .Settings.clipboardHistory, bottomDivider: true) {
                Toggle(
                    .Settings.saveDuplicateClipboardContent,
                    isOn: Binding($allowsDuplicateHistory)
                )
                Toggle(
                    .Settings.replaceThePreviousEntry,
                    isOn: Binding($overwritesDuplicateHistory)
                )
                .padding(.leading, 20)
                .disabled(!allowsDuplicateHistory)
                Toggle(
                    .Settings.excludePastedSnippetsFromHistory,
                    isOn: Binding($excludesSnippetsFromHistory)
                )
            }

            SettingsSection(title: .Settings.menuItems, bottomDivider: true) {
                Toggle(isOn: Binding($showsSearchBar)) {
                    HStack(spacing: 6) {
                        Text(.Settings.showSearchBarInShortcutMenus)
                        NewBadge(viewCount: Binding($searchSettingsViewCount), settingValue: showsSearchBar)
                    }
                }
                Toggle(
                    .Settings.markMenuItemsWithNumbers,
                    isOn: Binding($marksMenuItemsWithNumbers)
                )
                Toggle(
                    .Settings.startNumberingAt0,
                    isOn: Binding($startsMenuItemTitlesAtZero)
                )
                .padding(.leading, 20)
                .disabled(!marksMenuItemsWithNumbers)
                Toggle(
                    .Settings.useNumberKeysAsShortcuts,
                    isOn: Binding($addsNumericKeyEquivalents)
                )
                Toggle(
                    .Settings.showSnippetsAboveHistory,
                    isOn: Binding($showsSnippetsAboveHistory)
                )
                Toggle(
                    .Settings.highlightTheFirstItemWhenOpeningTheMenuWithAShortcut,
                    isOn: Binding($highlightsFirstItemOnPopUp)
                )
                Text(.Settings.firstItemHighlightDescription)
                    .settingDescription()
            }

            SettingsSection(title: .Settings.clearHistory, bottomDivider: true) {
                Toggle(
                    .Settings.addAMenuItemToClearClipboardHistory,
                    isOn: Binding($showsClearHistoryMenuItem)
                )
                Toggle(
                    .Settings.showAWarningBeforeClearingHistory,
                    isOn: Binding($showsClearHistoryAlert)
                )
                .padding(.leading, 20)
                .disabled(!showsClearHistoryMenuItem)
            }

            SettingsSection(title: .Settings.tooltips, bottomDivider: true) {
                Toggle(
                    .Settings.showTooltipsOnMenuItems,
                    isOn: Binding($showsToolTipsOnMenuItems)
                )
                HStack {
                    Text(.Settings.maximumCharacters)
                    SettingsNumberField(
                        value: Binding($maximumToolTipLength),
                        in: 1...10000,
                        unit: .Settings.characters
                    )
                }
                .padding(.leading, 20)
                .disabled(!showsToolTipsOnMenuItems)
            }

            SettingsSection(title: .Settings.previews) {
                Toggle(
                    .Settings.showImages,
                    isOn: Binding($showsImagesInMenu)
                )
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    SettingsNumberField(
                        value: Binding($thumbnailWidth),
                        in: 1...512,
                        unit: .Settings.px,
                        caption: .Settings.width
                    )
                    SettingsNumberField(
                        value: Binding($thumbnailHeight),
                        in: 1...512,
                        unit: .Settings.px,
                        caption: .Settings.height
                    )
                }
                .padding(.leading, 20)
                .disabled(!showsImagesInMenu)
                Toggle(
                    .Settings.showColorCodePreview,
                    isOn: Binding($showsColorPreviewInMenu)
                )
                Toggle(
                    .Settings.parseColorCodesWithoutHash,
                    isOn: Binding($parsesColorCodesWithoutHash)
                )
                .padding(.leading, 20)
                .disabled(!showsColorPreviewInMenu)
                Toggle(
                    .Settings.parseCSSNamedColors,
                    isOn: Binding($parsesCSSNamedColors)
                )
                .padding(.leading, 20)
                .disabled(!showsColorPreviewInMenu)
                Text(.Settings.colorCodeParsingDescription)
                    .settingDescription()
                    .padding(.leading, 20)
            }
        }
    }
}
