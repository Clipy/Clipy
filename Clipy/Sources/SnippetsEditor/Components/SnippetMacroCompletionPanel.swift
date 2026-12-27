//
//  SnippetMacroCompletionPanel.swift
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

final class SnippetMacroCompletionPanel: NSPanel {
    typealias Example = SnippetMacroCatalog.Example

    private static let rowHeight: CGFloat = 24
    private static let inset: CGFloat = 5
    private static let columnID = NSUserInterfaceItemIdentifier("suggestion")

    // A stretchable mask rounds both the material and the window shadow as the list resizes.
    private static let backgroundMask: NSImage = {
        let radius: CGFloat = 10
        let side = 2 * radius + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        return image
    }()

    private let table = NSTableView()
    private var items: [Example] = [] {
        didSet { table.reloadData() }
    }
    private var onSelect: ((Example) -> Void)?

    override var canBecomeKey: Bool { false }

    init() {
        let bounds = NSRect(origin: .zero, size: Self.size(for: 1))
        super.init(contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none

        let background = NSVisualEffectView(frame: bounds)
        background.material = .windowBackground
        background.blendingMode = .withinWindow
        background.maskImage = Self.backgroundMask
        contentView = background

        let scrollView = NSScrollView(frame: bounds.insetBy(dx: 0, dy: Self.inset))
        scrollView.autoresizingMask = [.width, .height]
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        background.addSubview(scrollView)

        table.headerView = nil
        table.style = .plain
        table.backgroundColor = .clear
        table.rowHeight = Self.rowHeight
        table.intercellSpacing = .zero
        table.addTableColumn(NSTableColumn(identifier: Self.columnID))
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(accept)
        scrollView.documentView = table
        table.sizeLastColumnToFit()
    }

    private static func size(for count: Int) -> NSSize {
        NSSize(width: 380, height: CGFloat(min(count, 7)) * rowHeight + 2 * inset)
    }

    func show(_ suggestions: [Example], at anchor: NSRect, in window: NSWindow, onSelect: @escaping (Example) -> Void) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(anchor.origin) }) ?? window.screen else {
            return dismiss()
        }
        items = suggestions
        self.onSelect = onSelect
        let size = Self.size(for: items.count)
        let visible = screen.visibleFrame
        let left = min(max(anchor.minX - 16, visible.minX), visible.maxX - size.width)
        let below = anchor.minY - size.height - 4
        let bottom = below >= visible.minY ? below : anchor.maxY + 4
        setFrame(NSRect(origin: NSPoint(x: left, y: bottom), size: size), display: false)
        select(row: 0)

        guard parent == nil else { return }
        window.addChildWindow(self, ordered: .above)
        NotificationCenter.default.addObserver(self, selector: #selector(dismiss(_:)), name: NSWindow.didResignKeyNotification, object: window)
    }

    @objc func dismiss(_ notification: Notification? = nil) {
        guard let parent else { return }
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: parent)
        parent.removeChildWindow(self)
        orderOut(nil)
        onSelect = nil
        items = []
    }

    func handle(_ command: Selector) -> Bool {
        guard parent != nil else { return false }
        switch command {
        case #selector(NSResponder.moveUp(_:)): select(row: table.selectedRow - 1)
        case #selector(NSResponder.moveDown(_:)): select(row: table.selectedRow + 1)
        case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)): accept()
        case #selector(NSResponder.cancelOperation(_:)), #selector(NSResponder.complete(_:)): dismiss()
        default: return false
        }
        return true
    }

    private func select(row: Int) {
        guard items.indices.contains(row) else { return }
        table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        table.scrollRowToVisible(row)
    }

    @objc private func accept() {
        guard items.indices.contains(table.selectedRow), let onSelect else { return }
        let item = items[table.selectedRow]
        dismiss()
        onSelect(item)
    }
}

// MARK: - Suggestions
extension SnippetMacroCompletionPanel: NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int { items.count }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        Row()
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let cell = tableView.makeView(withIdentifier: Self.columnID, owner: nil) as? Cell ?? Cell()
        cell.code.stringValue = items[row].code
        cell.title.stringValue = String(localized: items[row].title)
        return cell
    }

    private final class Row: NSTableRowView {
        // The editor keeps focus, but the current suggestion is an active selection.
        override var interiorBackgroundStyle: NSView.BackgroundStyle {
            isSelected ? .emphasized : .normal
        }

        override func drawSelection(in dirtyRect: NSRect) {
            NSColor.controlAccentColor.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: inset, dy: 0), xRadius: 6, yRadius: 6).fill()
        }
    }

    private final class Cell: NSTableCellView {
        let code = NSTextField(labelWithString: "")
        let title = NSTextField(labelWithString: "")

        init() {
            super.init(frame: .zero)
            identifier = columnID
            code.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
            code.lineBreakMode = .byTruncatingMiddle
            title.textColor = .secondaryLabelColor
            title.lineBreakMode = .byTruncatingTail
            title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            for label in [code, title] {
                label.translatesAutoresizingMaskIntoConstraints = false
                addSubview(label)
                label.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
            }
            NSLayoutConstraint.activate([
                code.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
                code.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, multiplier: 0.65),
                title.leadingAnchor.constraint(greaterThanOrEqualTo: code.trailingAnchor, constant: 12),
                title.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16)
            ])
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { return nil }
    }
}
