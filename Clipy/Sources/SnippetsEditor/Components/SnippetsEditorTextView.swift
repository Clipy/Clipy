//
//  SnippetsEditorTextView.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/07/05.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import SwiftUI

struct SnippetsEditorTextView: NSViewRepresentable {
    let content: String
    let placeholder: String
    let onEdit: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onEdit: onEdit)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = TextView.scrollableTextView()
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true

        guard let textView = scrollView.documentView as? TextView else { return scrollView }

        textView.layoutManager?.allowsNonContiguousLayout = true
        textView.font = NSFont.systemFont(ofSize: 14)
        textView.enabledTextCheckingTypes = 0
        textView.smartInsertDeleteEnabled = false
        textView.isRichText = false
        textView.allowsUndo = true
        textView.textContainerInset = NSSize(width: 16, height: 12)
        textView.textContainer?.lineFragmentPadding = 0
        textView.delegate = context.coordinator

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? TextView else { return }
        context.coordinator.onEdit = onEdit
        textView.placeholder = placeholder
        textView.updateContent(content)
    }

    private final class TextView: NSTextView {
        var placeholder = "" {
            didSet {
                guard placeholder != oldValue, string.isEmpty else { return }
                needsDisplay = true
            }
        }
        private var wasEmpty = true

        func updateContent(_ content: String) {
            guard string != content else { return }
            breakUndoCoalescing()
            undoManager?.removeAllActions()
            string = content
            updatePlaceholder()
        }

        override func draw(_ dirtyRect: NSRect) {
            super.draw(dirtyRect)
            guard string.isEmpty, let font else { return }
            let rect = bounds.insetBy(dx: textContainerInset.width, dy: textContainerInset.height)
            placeholder.draw(in: rect, withAttributes: [.font: font, .foregroundColor: NSColor.placeholderTextColor])
        }

        override func didChangeText() {
            super.didChangeText()
            updatePlaceholder()
        }

        private func updatePlaceholder() {
            let isEmpty = string.isEmpty
            guard wasEmpty != isEmpty else { return }
            wasEmpty = isEmpty
            needsDisplay = true
        }
    }

    // MARK: - Coordinator
    final class Coordinator: NSObject, NSTextViewDelegate {
        private let undoManager = UndoManager()
        var onEdit: (String) -> Void

        init(onEdit: @escaping (String) -> Void) {
            self.onEdit = onEdit
            super.init()
        }

        func undoManager(for view: NSTextView) -> UndoManager? {
            undoManager
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            onEdit(textView.string)
        }
    }
}
