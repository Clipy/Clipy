// 
//  Accessibility.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
// 
//  Created by Shunsuke Furubayashi on 2026/06/25.
// 
//  Copyright © 2015-2026 Clipy Project.
//

import Cocoa

enum Accessibility {
    enum SettingsPane {
        case accessibility
        case deviceControl
        case protectionOverride

        static var current: Self {
            if #available(macOS 27.3, *) { return .protectionOverride }
            if #available(macOS 27, *) { return .deviceControl }
            return .accessibility
        }
    }

    struct Target: Equatable {
        let processIdentifier: pid_t
        let bundleIdentifier: String?
        let name: String

        @MainActor
        static var frontmost: Self? {
            guard let app = NSWorkspace.shared.frontmostApplication,
                  !app.isTerminated, app.processIdentifier > 0 else {
                return nil
            }
            return Self(
                processIdentifier: app.processIdentifier,
                bundleIdentifier: app.bundleIdentifier,
                name: app.localizedName ?? app.bundleIdentifier ?? ""
            )
        }
    }

    enum Access {
        case allowed
        case needsPermission
        case unavailable
    }

    private static let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String

    static func requestAccessIfNeeded() {
        guard !hasGeneralAccess() else { return }
        _ = AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
    }

    @available(macOS 27.3, *)
    static func access(to target: Target, prompt: Bool = false) -> Access {
        let targetKey = kAXTrustedCheckOptionTargetBundleIdentifier as String
        let allApplications = kAXTrustedCheckTargetAllApplications as String
        guard let identifier = target.bundleIdentifier, !identifier.isEmpty, identifier != allApplications else {
            // Without a bundle ID, only check for an existing all-apps grant.
            guard !prompt else { return .unavailable }
            let trusted = AXIsProcessTrustedWithOptions([targetKey: allApplications, promptKey: false] as CFDictionary)
            return trusted ? .allowed : .unavailable
        }
        let options: [String: Any] = [targetKey: identifier, promptKey: prompt]
        let trusted = AXIsProcessTrustedWithOptions(options as CFDictionary)
        return trusted ? .allowed : .needsPermission
    }

    static func hasGeneralAccess() -> Bool {
        if AXIsProcessTrustedWithOptions([promptKey: false] as CFDictionary) {
            return true
        }
        // AXIsProcessTrustedWithOptions can return false for unsigned/ad-hoc signed
        // builds even when accessibility is granted. Verify with a practical test
        // before showing any prompt.
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(
            AXUIElementCreateSystemWide(),
            kAXFocusedApplicationAttribute as CFString,
            &value
        )
        // .success means an app has focus and we got it — trust is granted.
        // .noValue means no app has focus (e.g. menu just closed) but the API
        // accepted the call — trust is still granted.
        // .apiDisabled or .cannotComplete means no trust.
        return result == .success || result == .noValue
    }

    @MainActor
    private static func openPermissionSettings(for target: Target?) {
        if #available(macOS 27.3, *) {
            guard let target else { return }
            _ = access(to: target, prompt: true)
            _ = openSettings()
        } else if !openSettings() {
            requestAccessIfNeeded()
        }
    }

    @MainActor
    private static func openSettings() -> Bool {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return false }
        return NSWorkspace.shared.open(url)
    }

    @MainActor
    static func showAlert(for target: Target?) {
        let alert = NSAlert()
        switch SettingsPane.current {
        case .accessibility:
            alert.messageText = String(localized: .pleaseAllowAccessibility)
            alert.informativeText = String(localized: .allowClipyInSystemSettingsPrivacySecurityAccessibility)
        case .deviceControl:
            alert.messageText = String(localized: .automaticPastePermission)
            alert.informativeText = String(localized: .deviceControlInstructions)
        case .protectionOverride:
            guard let target else { return }
            alert.messageText = String(localized: .automaticPastePermissionForApp(target.name))
            alert.informativeText = String(localized: .protectionOverrideInstructions)
        }
        alert.addButton(withTitle: String(localized: .openSystemSettings))
        alert.addButton(withTitle: String(localized: .notNow)).keyEquivalent = "\u{1b}"
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            openPermissionSettings(for: target)
            return
        }
        if let target, NSApp.isActive,
           let app = NSRunningApplication(processIdentifier: target.processIdentifier),
           app.bundleIdentifier == target.bundleIdentifier {
            app.activate()
        }
    }
}
