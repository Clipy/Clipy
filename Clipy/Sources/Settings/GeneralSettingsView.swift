//
//  GeneralSettingsView.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/09/16.
//
//  Copyright © 2015-2026 Clipy Project.
//

import Dependencies
import Settings
import Sharing
import SwiftUI
import UniformTypeIdentifiers

struct GeneralSettingsView: View {
    @Shared(.isLaunchAtLogin)
    private var isLaunchAtLogin
    @Shared(.pastesAutomatically)
    private var pastesAutomatically
    @Shared(.maximumHistoryCount)
    private var maximumHistoryCount
    @Shared(.reordersClipsAfterPasting)
    private var reordersClipsAfterPasting
    @Shared(.clearsHistoryOnQuit)
    private var clearsHistoryOnQuit
    @Shared(.clearsHistoryPeriodically)
    private var clearsHistoryPeriodically
    @Shared(.historyClearInterval)
    private var historyClearInterval
    @Shared(.statusItemDisplayMode)
    private var statusItemDisplayMode
    @Shared(.appearance)
    private var appearance
    @Shared(.collectsCrashReports)
    private var collectsCrashReports

    var body: some View {
        SettingsGrid {
            SettingsSection(title: .Settings.behavior, bottomDivider: true) {
                Toggle(
                    .Settings.launchOnLogin,
                    isOn: Binding($isLaunchAtLogin)
                )
                Toggle(
                    .Settings.pasteAutomaticallyAfterSelection,
                    isOn: Binding($pastesAutomatically)
                )
            }

            SettingsSection(title: .Settings.historyLimit) {
                SettingsNumberField(
                    value: Binding($maximumHistoryCount),
                    in: 1...1000
                )
            }

            SettingsSection(title: .Settings.sortHistoryBy, bottomDivider: true) {
                Picker(
                    .Settings.sortHistoryBy,
                    selection: Binding($reordersClipsAfterPasting)
                ) {
                    Text(.Settings.dateCreated)
                        .tag(false)
                    Text(.Settings.lastUsed)
                        .tag(true)
                }
                .labelsHidden()
                .fixedSize(horizontal: true, vertical: false)
            }

            SettingsSection(title: .Settings.automaticHistoryDeletion, bottomDivider: true) {
                Toggle(
                    .Settings.clearHistoryWhenClipyQuits,
                    isOn: Binding($clearsHistoryOnQuit)
                )
                Toggle(
                    .Settings.clearHistoryPeriodically,
                    isOn: Binding($clearsHistoryPeriodically)
                )
                Picker(
                    .Settings.clearHistoryPeriodically,
                    selection: Binding($historyClearInterval)
                ) {
                    ForEach(HistoryClearInterval.allCases, id: \.self) { interval in
                        Text(interval.title).tag(interval)
                    }
                }
                .labelsHidden()
                .fixedSize(horizontal: true, vertical: false)
                .padding(.leading, 20)
                .disabled(!clearsHistoryPeriodically)
                Text(.Settings.historyClearIntervalDescription)
                    .settingDescription()
            }

            SettingsSection(title: .Settings.historyBackup, bottomDivider: true) {
                HistoryBackupButtons()
                Text(.Settings.historyBackupDescription)
                    .settingDescription()
            }

            SettingsSection(title: .Settings.menuBarIcon) {
                Picker(
                    .Settings.menuBarIcon,
                    selection: Binding($statusItemDisplayMode)
                ) {
                    Image(.statusbarMenuBlack)
                        .accessibilityLabel(Text(.Settings.standard))
                        .tag(1)
                    Image(.statusbarMenuWhite)
                        .accessibilityLabel(Text(.Settings.reversed))
                        .tag(2)
                    Text(.Settings.hidden)
                        .tag(0)
                }
                .labelsHidden()
                .fixedSize(horizontal: true, vertical: false)
            }

            SettingsSection(title: .Settings.appearance) {
                Picker(
                    .Settings.appearance,
                    selection: Binding($appearance)
                ) {
                    Text(.Settings.followSystem)
                        .tag(Appearance.system)
                    Divider()
                    Text(.Settings.light)
                        .tag(Appearance.light)
                    Text(.Settings.dark)
                        .tag(Appearance.dark)
                }
                .labelsHidden()
                .fixedSize(horizontal: true, vertical: false)
            }

            SettingsSection(title: .Settings.preferredLanguage, bottomDivider: true) {
                PreferredLanguagePicker()
                Text(.Settings.changesTakeEffectTheNextTimeClipyLaunches)
                    .settingDescription()
            }

            SettingsSection(title: .Settings.diagnostics) {
                Toggle(
                    .Settings.sendCrashReportsAndUsageLogs,
                    isOn: Binding($collectsCrashReports)
                )
                Text(.Settings.changesTakeEffectTheNextTimeClipyLaunchesUsageLogsDoNotIncludePersonalInformationOrCopiedContent)
                    .settingDescription()
            }
        }
    }
}

private struct PreferredLanguagePicker: View {
    private let appLanguage = AppLanguage()
    @State private var selection: String?

    var body: some View {
        Picker(
            .Settings.preferredLanguage,
            selection: Binding(
                get: { selection },
                set: { language in
                    appLanguage.selectedLanguage = language
                    selection = language
                }
            )
        ) {
            Text(.Settings.followSystem)
                .tag(String?.none)
            Divider()
            ForEach(AppLanguage.supportedLanguages, id: \.self) { language in
                Text(verbatim: AppLanguage.displayName(for: language))
                    .tag(language)
            }
        }
        .labelsHidden()
        .fixedSize(horizontal: true, vertical: false)
        .onAppear { selection = appLanguage.selectedLanguage }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            selection = appLanguage.selectedLanguage
        }
    }
}

private struct HistoryBackupButtons: View {
    private enum ImportResult {
        case succeeded
        case failed

        var title: Text {
            switch self {
            case .succeeded: Text(.Settings.historyImported)
            case .failed: Text(.Settings.unableToImportHistory)
            }
        }
    }

    @Dependency(\.pasteboardHistoryTransfer)
    private var pasteboardHistoryTransfer

    @State private var isImporting = false
    @State private var isExporting = false
    @State private var exportFile: PasteboardHistoryXMLFile?
    @State private var importResult: ImportResult?

    var body: some View {
        HStack {
            Button(.Settings.exportHistory) {
                exportFile = pasteboardHistoryTransfer.makeExportFile()
                isExporting = true
            }
            Button(.Settings.importHistory) {
                isImporting = true
            }
        }
        .fileExporter(
            isPresented: $isExporting,
            item: exportFile,
            defaultFilename: "clipy_history.xml",
            onCompletion: { result in
                exportFile = nil
                guard case .failure = result else { return }
                NSSound.beep()
            },
            onCancellation: {
                exportFile = nil
            }
        )
        .fileImporter(
            isPresented: $isImporting,
            allowedContentTypes: [.xml],
            onCompletion: { result in
                guard case .success(let url) = result else {
                    NSSound.beep()
                    return
                }
                importHistory(from: url)
            }
        )
        .fileDialogDefaultDirectory(URL(fileURLWithPath: NSHomeDirectory()))
        .alert(
            importResult.map(\.title) ?? Text(verbatim: ""),
            isPresented: Binding(
                get: { importResult != nil },
                set: { if !$0 { importResult = nil } }
            ),
            presenting: importResult,
            actions: { _ in },
            message: { result in
                if result == .failed {
                    Text(.Settings.historyImportFailedDescription)
                }
            }
        )
    }

    private func importHistory(from url: URL) {
        do {
            let file = try PasteboardHistoryXMLFile(contentsOf: url)
            pasteboardHistoryTransfer.importHistories(from: file)
            importResult = .succeeded
        } catch {
            importResult = .failed
        }
    }
}
