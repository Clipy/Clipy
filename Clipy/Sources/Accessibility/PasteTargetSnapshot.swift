//
//  PasteTargetSnapshot.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/18.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import Dependencies

/// Capture the focused control and its selection before sending the paste shortcut.
@MainActor
struct PasteTargetSnapshot {
    private let element: AXUIElement
    private let pid: pid_t
    private let original: CFRange

    init?(processIdentifier: pid_t? = nil) {
        guard let pid = processIdentifier ?? NSWorkspace.shared.frontmostApplication?.processIdentifier,
              let element = Self.focusedElement(for: pid),
              let original = Self.selection(in: element) else { return nil }
        self.pid = pid
        self.element = element
        self.original = original
    }

    private static func focusedElement(for pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.15)
        guard let focused = attribute(kAXFocusedUIElementAttribute, of: app),
              CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = unsafeDowncast(focused, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(element, 0.15)
        guard attribute(kAXSubroleAttribute, of: element) as? String != kAXSecureTextFieldSubrole else { return nil }
        return element
    }

    private static func selection(in element: AXUIElement) -> CFRange? {
        guard let value = attribute(kAXSelectedTextRangeAttribute, of: element),
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(unsafeDowncast(value, to: AXValue.self), .cfRange, &range),
              range.location >= 0, range.length >= 0 else { return nil }
        return range
    }

    private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success else { return nil }
        return result
    }

    // Paste is asynchronous. Never send arrow keys to an unverified or newly focused window.
    func restoreCursorAfterPaste(offset: Int, length: Int) async {
        @Dependency(\.continuousClock) var clock

        guard original.location <= Int.max - length else { return }
        for attempt in 0..<10 {
            if attempt > 0 {
                do {
                    try await clock.sleep(for: .milliseconds(20))
                } catch {
                    return
                }
            }
            guard !Task.isCancelled,
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                  let current = Self.focusedElement(for: pid), CFEqual(current, element),
                  let range = Self.selection(in: element) else { return }
            if range.location == original.location, range.length == original.length { continue }
            guard range.location == original.location + length, range.length == 0 else { return }
            var target = CFRange(location: original.location + offset, length: 0)
            guard let value = AXValueCreate(.cfRange, &target) else { return }
            AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, value)
            return
        }
    }
}
