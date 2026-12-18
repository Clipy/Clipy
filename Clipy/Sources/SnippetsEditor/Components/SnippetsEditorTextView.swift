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
    let insertion: Insertion
    var bottomInset: CGFloat = 0
    let onEdit: (String) -> Void

    @MainActor
    final class Insertion {
        weak var textView: TextView?

        func insert(_ token: String) {
            guard let textView else { return }
            textView.window?.makeFirstResponder(textView)
            textView.insertMacro(token, replacing: textView.selectedRange())
            textView.scrollRangeToVisible(textView.selectedRange())
        }
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = TextView.scrollableTextView()
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets.bottom = bottomInset
        insertion.textView = scrollView.documentView as? TextView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? TextView else { return }
        textView.onEdit = onEdit
        textView.placeholder = placeholder
        textView.updateContent(content)
    }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: ()) {
        (scrollView.documentView as? TextView)?.dismissCompletion()
    }

    final class TextView: NSTextView, NSTextViewDelegate, NSTextStorageDelegate {
        var onEdit: ((String) -> Void)?
        var placeholder = "" {
            didSet {
                guard placeholder != oldValue, string.isEmpty else { return }
                needsDisplay = true
            }
        }

        private let editorUndoManager = UndoManager()
        private var wasEmpty = true
        private var editedRange: NSRange?
        private var completionPanel: SnippetMacroCompletionPanel?
        private var isTyping = false

        func undoManager(for view: NSTextView) -> UndoManager? {
            editorUndoManager
        }

        override static func scrollableTextView() -> NSScrollView {
            let scrollView = super.scrollableTextView()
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
            textView.delegate = textView
            textView.textStorage?.delegate = textView

            let viewport = scrollView.contentView
            let center = NotificationCenter.default
            center.addObserver(textView, selector: #selector(caretDidMove(_:)), name: didChangeSelectionNotification, object: textView)
            center.addObserver(textView, selector: #selector(caretDidMove(_:)), name: NSView.boundsDidChangeNotification, object: viewport)

            return scrollView
        }

        // MARK: - Macro Completion
        private var macroAtCaret: SnippetMacroCompletion? {
            guard !hasMarkedText(), selectedRanges.count == 1, selectedRange().length == 0 else {
                return nil
            }
            return SnippetMacroCompletion(in: string, at: selectedRange().location)
        }

        override func insertText(_ insertString: Any, replacementRange: NSRange) {
            let input = (insertString as? NSAttributedString)?.string ?? insertString as? String
            edit(completing: input?.utf16.count == 1) {
                super.insertText(insertString, replacementRange: replacementRange)
            }
        }

        override func deleteBackward(_ sender: Any?) {
            edit(completing: true) {
                super.deleteBackward(sender)
            }
        }

        private func edit(completing: Bool, _ change: () -> Void) {
            isTyping = completing && !hasMarkedText()
            change()
            guard isTyping else { return }
            isTyping = false
            updateCompletion(macroAtCaret)
        }

        override func doCommand(by selector: Selector) {
            if !hasMarkedText(), completionPanel?.handle(selector) == true { return }
            super.doCommand(by: selector)
        }

        override func complete(_ sender: Any?) {
            guard let completion = macroAtCaret else { return super.complete(sender) }
            updateCompletion(completion)
        }

        private func updateCompletion(_ completion: SnippetMacroCompletion?) {
            guard let window, window.firstResponder === self, let completion else {
                return dismissCompletion()
            }
            let suggestions = completion.suggestions
            guard !suggestions.isEmpty else {
                return dismissCompletion()
            }

            let anchor = firstRect(forCharacterRange: completion.queryRange, actualRange: nil)
            guard anchor.height > 0 else { return dismissCompletion() }
            let panel = completionPanel ?? SnippetMacroCompletionPanel()
            completionPanel = panel
            panel.show(suggestions, at: anchor, in: window) { [weak self] example in
                guard let self, macroAtCaret == completion else { return }
                insertMacro(completion.replacement(for: example), replacing: completion.replacementRange)
            }
        }

        func insertMacro(_ token: String, replacing range: NSRange) {
            breakUndoCoalescing()
            insertText(token, replacementRange: range)
            breakUndoCoalescing()
        }

        @objc private func caretDidMove(_ notification: Notification) {
            if !isTyping {
                dismissCompletion()
            }
        }

        func dismissCompletion() {
            completionPanel?.dismiss()
        }

        override func resignFirstResponder() -> Bool {
            dismissCompletion()
            return super.resignFirstResponder()
        }

        // MARK: - Macro Highlighting
        func textStorage(_ textStorage: NSTextStorage, didProcessEditing mask: NSTextStorageEditActions, range: NSRange, changeInLength delta: Int) {
            if mask.contains(.editedCharacters) {
                editedRange = range
            }
        }

        private func highlightMacros(in edit: NSRange?) {
            guard let layoutManager, !string.isEmpty else { return }
            let text = string as NSString
            var lines = edit ?? NSRange(location: 0, length: text.length)
            // Include the next character so a newly inserted newline rechecks both halves.
            if NSMaxRange(lines) < text.length { lines.length += 1 }
            lines = text.lineRange(for: lines)
            layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: lines)
            for var token in SnippetMacro.Template(text.substring(with: lines)).macroRanges {
                token.location += lines.location
                layoutManager.addTemporaryAttribute(.foregroundColor, value: NSColor.controlAccentColor, forCharacterRange: token)
            }
        }

        // MARK: - Content
        func updateContent(_ content: String) {
            guard !hasMarkedText(), string != content else { return }
            dismissCompletion()
            breakUndoCoalescing()
            editorUndoManager.removeAllActions()
            string = content
            refreshDisplay()
        }

        override func draw(_ dirtyRect: NSRect) {
            super.draw(dirtyRect)
            guard string.isEmpty, let font else { return }
            let rect = bounds.insetBy(dx: textContainerInset.width, dy: textContainerInset.height)
            placeholder.draw(in: rect, withAttributes: [.font: font, .foregroundColor: NSColor.placeholderTextColor])
        }

        override func didChangeText() {
            super.didChangeText()
            refreshDisplay()
            if !hasMarkedText() {
                onEdit?(string)
            }
        }

        private func refreshDisplay() {
            if !hasMarkedText() {
                highlightMacros(in: editedRange)
            }
            editedRange = nil

            let isEmpty = string.isEmpty
            guard wasEmpty != isEmpty else { return }
            wasEmpty = isEmpty
            needsDisplay = true
        }
    }
}
