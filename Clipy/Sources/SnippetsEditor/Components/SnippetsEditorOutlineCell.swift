//
//  SnippetsEditorOutlineCell.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/14.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit

final class SnippetsEditorOutlineCell: NSTableCellView {
    static let reuseIdentifier = NSUserInterfaceItemIdentifier("SnippetsEditorOutlineCell")

    private var onRename: ((String) -> Void)?

    var isItemEnabled = true {
        didSet {
            guard oldValue != isItemEnabled else { return }
            textField?.textColor = isItemEnabled ? .labelColor : .disabledControlTextColor
            imageView?.contentTintColor = isItemEnabled ? nil : .disabledControlTextColor
            updateIconOpacity()
        }
    }

    override var backgroundStyle: NSView.BackgroundStyle {
        didSet { updateIconOpacity() }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        identifier = Self.reuseIdentifier

        let iconImageView = NSImageView()
        iconImageView.setAccessibilityElement(false)
        addSubview(iconImageView)
        imageView = iconImageView

        let titleTextField = NSTextField(labelWithString: "")
        titleTextField.isEditable = true
        titleTextField.usesSingleLineMode = true
        titleTextField.lineBreakMode = .byTruncatingTail
        titleTextField.setAccessibilityLabel(String(localized: .SnippetsEditor.title))
        titleTextField.delegate = self
        addSubview(titleTextField)
        textField = titleTextField
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with item: SnippetsEditorState.Item, title: String, isEnabled: Bool, onRename: @escaping (String) -> Void) {
        imageView?.image = item.image?.withSymbolConfiguration(.init(scale: .medium))
        isItemEnabled = isEnabled
        textField?.stringValue = title
        self.onRename = onRename
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onRename = nil
    }

    private func updateIconOpacity() {
        // AppKit draws template images in white on emphasized rows regardless of their tint.
        imageView?.alphaValue = !isItemEnabled && backgroundStyle == .emphasized ? 0.7 : 1
    }
}

extension SnippetsEditorOutlineCell: NSTextFieldDelegate {
    func control(_ control: NSControl, textShouldEndEditing fieldEditor: NSText) -> Bool {
        !fieldEditor.string.isEmpty
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        guard let textField else { return }
        onRename?(textField.stringValue)
    }
}

private extension SnippetsEditorState.Item {
    var image: NSImage? {
        switch self {
        case .folder:
            Symbol.folder.image
        case .snippet:
            Symbol.textQuote.image
        }
    }
}
