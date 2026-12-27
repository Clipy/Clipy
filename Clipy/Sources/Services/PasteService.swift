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
import Combine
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

    private var afterPasteTask: Task<Void, Never>?

    @Dependency(\.clipService)
    private var clipService
    @Dependency(\.mainQueue)
    private var mainQueue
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
                guard let self else {
                    return .failed
                }
                let written = isPastePlainText
                    ? write(content.stringValue, isConcealed: content.types.contains(.concealed), to: pasteboard)
                    : content.writeObjects(to: pasteboard)
                guard written else {
                    return .failed
                }
                if isPasteAndDeleteHistory {
                    clipService.ignoreCurrentPasteboardChange()
                }
                if isDeleteHistory || isPasteAndDeleteHistory {
                    clipService.delete(id: id)
                }
                return .copied()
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
                guard let self else { return .failed }
                let template = SnippetMacro.Template(snippet.content)
                guard let expansion = try? template.expand(using: pasteboard),
                      write(expansion.text, isConcealed: expansion.isConcealed, to: pasteboard) else {
                    return .failed
                }
                if excludesSnippetsFromHistory {
                    clipService.ignoreCurrentPasteboardChange()
                }
                guard let offset = expansion.cursor else {
                    return .copied()
                }
                let length = expansion.text.utf16.count
                guard offset < length else {
                    return .copied()
                }
                return .copied(
                    afterPaste: { snapshot in
                        await snapshot.restoreCursorAfterPaste(offset: offset, length: length)
                    }
                )
            }
        )
    }

    private func write(_ string: String?, isConcealed: Bool, to pasteboard: any PasteboardProtocol) -> Bool {
        guard let string else { return false }

        let item = NSPasteboardItem()
        guard item.setString(string, forType: .string) else { return false }
        if isConcealed, !item.setData(Data(), forType: .concealed) { return false }
        pasteboard.clearContents()
        return pasteboard.writeObjects([item])
    }
}

@MainActor
private extension PasteService {
    typealias AfterPaste = @MainActor (PasteTargetSnapshot) async -> Void

    enum CopyResult {
        case failed
        case copied(afterPaste: AfterPaste? = nil)
    }

    func paste(copyToPasteboard: @escaping @MainActor (any PasteboardProtocol) -> CopyResult) {
        mainQueue.schedule { [weak self] in
            guard let self else { return }
            afterPasteTask?.cancel()
            afterPasteTask = nil
            var needsPermission = false
            var permissionTarget: Accessibility.Target?
            clipService.withPasteboardMonitoringPaused { pasteboard in
                guard case let .copied(afterPaste) = copyToPasteboard(pasteboard) else {
                    NSSound.beep()
                    return
                }
                guard self.pastesAutomatically else { return }

                let snapshot: PasteTargetSnapshot?
                if #available(macOS 27.3, *) {
                    guard let target = Accessibility.Target.frontmost else { return }
                    switch Accessibility.access(to: target) {
                    case .allowed:
                        snapshot = afterPaste == nil ? nil : PasteTargetSnapshot(processIdentifier: target.processIdentifier)
                        // The annotated session delivers to the frontmost app, which can
                        // change while checking permission or reading the cursor position.
                        guard Accessibility.Target.frontmost == target else { return }
                    case .needsPermission:
                        needsPermission = true
                        permissionTarget = target
                        return
                    case .unavailable:
                        return
                    }
                } else {
                    guard Accessibility.hasGeneralAccess() else {
                        needsPermission = true
                        permissionTarget = Accessibility.Target.frontmost
                        return
                    }
                    snapshot = afterPaste == nil ? nil : PasteTargetSnapshot()
                }

                self.postPasteShortcut()
                if let afterPaste, let snapshot {
                    self.afterPasteTask = Task { await afterPaste(snapshot) }
                }
            }
            if needsPermission {
                Accessibility.showAlert(for: permissionTarget)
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
