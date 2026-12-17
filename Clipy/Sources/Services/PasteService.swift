//
//  PasteService.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Econa77 on 2016/11/23.
//
//  Copyright © 2015-2018 Clipy Project.
//

import Cocoa
import Dependencies
import Foundation
import Sauce
import Sharing

final class PasteService {

    // MARK: - Properties
    private var pasteMenu: NSMenuItem? = {
        NSApp.mainMenu?.items
            .flatMap { $0.submenu?.items ?? [] }
            .first { $0.action == #selector(NSText.paste(_:)) }
    }()

    @Dependency(\.clipService)
    private var clipService
    @Dependency(\.pasteboardHistoryRepository)
    private var pasteboardHistoryRepository
    @Dependency(\.snippetRepository)
    private var snippetRepository

    @Shared(.pastesPlainTextWithModifier)
    private var pastesPlainTextWithModifier
    @Shared(.plainTextPasteModifier)
    private var plainTextPasteModifier
    @Shared(.deletesHistoryWithModifier)
    private var deletesHistoryWithModifier
    @Shared(.historyDeletionModifier)
    private var historyDeletionModifier
    @Shared(.pastesAndDeletesHistoryWithModifier)
    private var pastesAndDeletesHistoryWithModifier
    @Shared(.pasteAndDeleteHistoryModifier)
    private var pasteAndDeleteHistoryModifier
    @Shared(.pastesAutomatically)
    private var pastesAutomatically
    @Shared(.excludesSnippetsFromHistory)
    private var excludesSnippetsFromHistory

    // MARK: - Modifiers
    private func isPressedModifier(_ setting: Int, in flags: NSEvent.ModifierFlags) -> Bool {
        switch setting {
        case 0:
            flags.contains(.command)
        case 1:
            flags.contains(.shift)
        case 2:
            flags.contains(.control)
        case 3:
            flags.contains(.option)
        default:
            false
        }
    }
}

// MARK: - Paste
@MainActor
extension PasteService {
    func paste(
        id: PasteboardHistory.ID,
        modifierFlags: NSEvent.ModifierFlags = NSEvent.modifierFlags
    ) {
        guard let content = pasteboardHistoryRepository.fetchContent(id: id) else {
            NSSound.beep()
            return
        }
        // Handling modifier actions
        let isPastePlainText = pastesPlainTextWithModifier && isPressedModifier(plainTextPasteModifier, in: modifierFlags)
        let isPasteAndDeleteHistory = pastesAndDeletesHistoryWithModifier && isPressedModifier(pasteAndDeleteHistoryModifier, in: modifierFlags)
        let isDeleteHistory = deletesHistoryWithModifier && isPressedModifier(historyDeletionModifier, in: modifierFlags)
        if isDeleteHistory && !isPastePlainText && !isPasteAndDeleteHistory {
            clipService.delete(id: id)
            return
        }

        paste(
            copyToPasteboard: { [weak self] pasteboard in
                guard let self else { return }
                if isPastePlainText {
                    write(content.stringValue ?? "", to: pasteboard)
                } else {
                    content.writeObjects(to: pasteboard)
                }
                if isPasteAndDeleteHistory {
                    clipService.ignoreCurrentPasteboardChange()
                }
                if isDeleteHistory || isPasteAndDeleteHistory {
                    clipService.delete(id: id)
                }
            }
        )
    }

    func paste(id: Snippet.ID) {
        guard let snippet = snippetRepository.fetchSnippet(id: id), snippet.isEnabled else {
            NSSound.beep()
            return
        }
        paste(
            copyToPasteboard: { [weak self] pasteboard in
                guard let self else { return }
                write(snippet.content, to: pasteboard)
                if excludesSnippetsFromHistory {
                    clipService.ignoreCurrentPasteboardChange()
                }
            }
        )
    }

    private func write(_ string: String, to pasteboard: any PasteboardProtocol) {
        pasteboard.declareTypes([.string], owner: nil)
        pasteboard.setString(string, forType: .string)
    }
}

@MainActor
private extension PasteService {
    func paste(copyToPasteboard: @escaping (any PasteboardProtocol) -> Void) {
        guard pastesAutomatically && Accessibility.isAccessibilityEnabled(isPrompt: false) else {
            clipService.withPasteboardMonitoringPaused(copyToPasteboard)
            if pastesAutomatically {
                Accessibility.showAccessibilityAuthenticationAlert()
            }
            return
        }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            clipService.withPasteboardMonitoringPaused { pasteboard in
                copyToPasteboard(pasteboard)
                self.postPasteShortcut()
            }
        }
    }

    func postPasteShortcut() {
        let modifier = pasteMenu?.keyEquivalentModifierMask ?? .command
        let keyCode = Sauce.shared.keyCode(for: pasteMenu?.key ?? .v, modifiers: .cocoa(modifier))
        let modifierFlags = CGEventFlags(rawValue: UInt64(modifier.rawValue))
        let source = CGEventSource(stateID: .combinedSessionState)
        // Disable local keyboard events while pasting
        source?.setLocalEventsFilterDuringSuppressionState([.permitLocalMouseEvents, .permitSystemDefinedEvents], state: .eventSuppressionStateSuppressionInterval)
        // Press paste keyboard shortcut
        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
        keyDown?.flags = modifierFlags
        // Release paste keyboard shortcut
        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        keyUp?.flags = modifierFlags
        // Post Paste Command
        keyDown?.post(tap: .cgAnnotatedSessionEventTap)
        keyUp?.post(tap: .cgAnnotatedSessionEventTap)
    }
}

extension DependencyValues {
    var pasteService: PasteService {
        get { self[PasteServiceKey.self] }
        set { self[PasteServiceKey.self] = newValue }
    }

    private enum PasteServiceKey: DependencyKey {
        static let liveValue = PasteService()
    }
}
