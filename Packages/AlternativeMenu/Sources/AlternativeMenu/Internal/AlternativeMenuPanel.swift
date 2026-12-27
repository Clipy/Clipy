//
//  AlternativeMenuPanel.swift
//  AlternativeMenu
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import SwiftUI

/// Positions one menu window and routes selection and scrolling to its view.
@MainActor
final class AlternativeMenuPanel: NSPanel {
    let menuView: AlternativeMenuView
    let minimumSymbolColumnWidth: CGFloat
    let toolTip = AlternativeMenuToolTip()
    private let acceptsKeyboard: Bool
    private(set) var items: [AlternativeMenuItem] = []
    private var anchorY: CGFloat = 0
    private var opensAbove = false
    private var wheelScrollRemainder: CGFloat = 0

    var onResignKey: (() -> Void)?

    override var canBecomeKey: Bool { acceptsKeyboard }
    override var canBecomeMain: Bool { false }

    // NSMenu keeps glass active even when a submenu does not have key focus.
    @objc private func _hasActiveAppearanceIgnoringKeyFocus() -> Bool { true }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        // Placement already reserves the bottom Dock; let the panel cover the menu bar area.
        frameRect
    }

    var selection: Int? { menuView.selection }
    var keepsSelectionOnScroll = false
    private var rowToClearOnUp: Int?
    var hasMarkedText: Bool { (firstResponder as? NSTextView)?.hasMarkedText() == true }
    var isHeaderControlFocused: Bool {
        menuView.hasHeader && (firstResponder is NSTextView || firstResponder is NSControl)
    }
    var isRightToLeft: Bool { menuView.userInterfaceLayoutDirection == .rightToLeft }

    convenience init(
        header: AlternativeMenuHeader? = nil,
        minimumSymbolColumnWidth: CGFloat = 0,
        acceptsKeyboard: Bool = true
    ) {
        self.init(
            menuView: AlternativeMenuView(header: header, minimumSymbolColumnWidth: minimumSymbolColumnWidth),
            minimumSymbolColumnWidth: minimumSymbolColumnWidth,
            acceptsKeyboard: acceptsKeyboard
        )
    }

    /// Move the dismissed panel's hosting view so the caller's header keeps its SwiftUI state.
    convenience init(replacing panel: AlternativeMenuPanel) {
        panel.onResignKey = nil
        panel.contentView = nil
        self.init(
            menuView: panel.menuView,
            minimumSymbolColumnWidth: panel.minimumSymbolColumnWidth,
            acceptsKeyboard: panel.acceptsKeyboard
        )
    }

    private init(menuView: AlternativeMenuView, minimumSymbolColumnWidth: CGFloat, acceptsKeyboard: Bool) {
        self.minimumSymbolColumnWidth = minimumSymbolColumnWidth
        self.acceptsKeyboard = acceptsKeyboard
        self.menuView = menuView
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        // Setting isFloatingPanel resets the level; restore it above the menu bar.
        level = .popUpMenu
        collectionBehavior = [.auxiliary, .stationary, .canJoinAllSpaces, .fullScreenAuxiliary]
        animationBehavior = .none
        alphaValue = 0
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isMovable = false
        isExcludedFromWindowsMenu = true
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = false
        acceptsMouseMovedEvents = true
        allowsToolTipsWhenApplicationIsInactive = true
        contentView = menuView
        // Match the glass menu's window shadow; earlier menus round only their background view.
        let cornerRadiusSelector = NSSelectorFromString("_setCornerRadius:")
        if #available(macOS 26.0, *), responds(to: cornerRadiusSelector) {
            typealias SetCornerRadius = @convention(c) (AnyObject, Selector, CGFloat) -> Void
            let invoke = unsafeBitCast(method(for: cornerRadiusSelector), to: SetCornerRadius.self)
            invoke(self, cornerRadiusSelector, AlternativeMenuStyle.current.cornerRadius)
        }
        menuView.growMenuHeightBy = { [weak self] distance in
            self?.growMenuHeight(by: distance) ?? 0
        }
    }

    func open(at point: NSPoint, anchorsToFirstItem: Bool = false) {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main else {
            return
        }
        guard menuView.hasHeader || items.contains(where: { !$0.isSeparator }) else {
            return
        }
        anchorY = point.y
        fitMenu(on: screen, openingAt: point, anchorsToFirstItem: anchorsToFirstItem)
        menuView.resetScrollPosition()
        alphaValue = 1
        makeKeyAndOrderFront(nil)
        menuView.layoutAndRevealSelection(opensAbove: opensAbove)
    }

    func openSubmenu(beside parent: AlternativeMenuPanel, rowFrame: NSRect?, prefersLeft: Bool) {
        guard let screen = rowFrame == nil ? NSScreen.screens.first : parent.screen else {
            return
        }
        let bounds = menuBounds(on: screen)
        let size = NSSize(
            width: fittedWidth(menuView.preferredWidth, screenWidth: screen.frame.width, availableWidth: bounds.width),
            height: ceil(menuView.preferredHeight)
        )
        let frame = AlternativeMenuSubmenuGeometry.frame(
            preferredSize: size,
            parentFrame: parent.frame,
            rowFrame: rowFrame,
            bounds: bounds,
            prefersLeft: prefersLeft
        )
        guard !frame.isEmpty else {
            return
        }
        setFrame(frame, display: false)
        menuView.resetScrollPosition()
        alphaValue = 1
        // Keep the submenu in front even when a click raises its parent.
        parent.addChildWindow(self, ordered: .above)
        menuView.layoutAndRevealSelection()
    }

    func dismiss() {
        // Cancel any in-flight fade and keep the hidden panel transparent during Space transitions.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            animator().alphaValue = 0
        }
        parent?.removeChildWindow(self)
        orderOut(nil)
        setItems([], highlightsFirstItem: false)
        makeFirstResponder(nil)
    }

    func animateDismissal(
        fading panels: [AlternativeMenuPanel],
        blinksSelection: Bool,
        fade: @escaping @MainActor ([AlternativeMenuPanel]) async -> Void = { panels in
            await withCheckedContinuation { continuation in
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.25
                    panels.forEach { $0.animator().alphaValue = 0 }
                } completionHandler: {
                    continuation.resume()
                }
            }
        },
        completion: @escaping @MainActor () -> Void
    ) -> Task<Void, Never> {
        Task {
            do {
                try Task.checkCancellation()
                // Confirmation blinks once; cancellation only fades the open menu chain.
                if blinksSelection {
                    menuView.hidesSelection = true
                    try await Task.sleep(for: .milliseconds(67))
                    menuView.hidesSelection = false
                    try await Task.sleep(for: .milliseconds(33))
                }
                await fade(panels)
                try Task.checkCancellation()
                completion()
            } catch {
                // Immediate dismissal or reopening cancels the animation.
            }
        }
    }

    override func resignKey() {
        super.resignKey()
        onResignKey?()
    }

    func setItems(
        _ items: [AlternativeMenuItem],
        highlightsFirstItem: Bool,
        keyEquivalent: (Int) -> AlternativeMenuKeyEquivalent.Display? = { _ in nil }
    ) {
        toolTip.hide()
        wheelScrollRemainder = 0
        self.items = items
        keepsSelectionOnScroll = false
        rowToClearOnUp = nil
        let selectedIndex = highlightsFirstItem ? items.firstIndex(where: \.isEnabled) : nil
        menuView.setRows(items, selectedIndex: selectedIndex, keyEquivalent: keyEquivalent)
    }

    func updateItems(
        _ items: [AlternativeMenuItem],
        highlightsFirstItem: Bool,
        keyEquivalent: (Int) -> AlternativeMenuKeyEquivalent.Display? = { _ in nil }
    ) {
        setItems(items, highlightsFirstItem: highlightsFirstItem, keyEquivalent: keyEquivalent)
        if let screen {
            fitMenu(on: screen)
        }
        menuView.resetScrollPosition()
        menuView.layoutAndRevealSelection()
    }

    func rowIndex(at point: NSPoint) -> Int? { menuView.rowIndex(at: convertPoint(fromScreen: point)) }

    func edgeScrollDirection(at point: NSPoint) -> CGFloat { menuView.edgeScrollDirection(at: convertPoint(fromScreen: point)) }
}

extension AlternativeMenuPanel {
    func selectRow(_ index: Int?, scroll: Bool = false, keepingSelectionOnScroll: Bool = false) {
        let index = index.flatMap { items.indices.contains($0) && items[$0].isEnabled ? $0 : nil }
        if index != rowToClearOnUp { rowToClearOnUp = nil }
        menuView.setSelection(index, fromKeyboard: keepingSelectionOnScroll)
        keepsSelectionOnScroll = menuView.isKeyboardSelection
        if scroll, let index { menuView.scrollRowToVisible(index) }
    }

    func moveSelection(by direction: Int, wrapping: Bool = false, isARepeat: Bool = false) {
        guard let current = selection else {
            moveToEdge(bottom: direction < 0)
            return
        }
        let isEnabled: (Int) -> Bool = { self.items[$0].isEnabled }
        let next = direction > 0
            ? items.indices.dropFirst(current + 1).first(where: isEnabled)
            : items.indices.prefix(current).last(where: isEnabled)
        if let next {
            let top = frame.maxY
            selectWithArrow(next, startingAt: min(current + 1, next))
            menuView.checkSubmenuAnchor(afterGrowingFrom: top, fromEnd: false)
        } else if wrapping && !isARepeat {
            moveToEdge(bottom: direction < 0)
        } else if current != (direction > 0 ? items.count - 1 : 0) {
            // A repeat must not restart at the opposite edge when wrapping.
            let keep = keepsSelectionOnScroll && (direction > 0 || current != rowToClearOnUp)
            menuView.scrollPastDisabledRows(down: direction > 0, keepingSelection: wrapping || keep)
            // On the next Up, NSMenu rechecks the last row against the new page.
            if current == items.count - 1, !menuView.countsUpArrowOnLastPage, !menuView.isKeyboardSelection {
                rowToClearOnUp = current
            }
        }
    }

    func moveToEdge(bottom: Bool) {
        let top = frame.maxY
        defer { menuView.checkSubmenuAnchor(afterGrowingFrom: top, fromEnd: bottom) }
        let target = bottom ? items.lastIndex(where: \.isEnabled) : items.firstIndex(where: \.isEnabled)
        // Repeated Home or End reveals the other side of an oversized row.
        if let target, target == (bottom ? items.indices.last : items.indices.first) {
            if selection != target {
                selectRow(target, scroll: true, keepingSelectionOnScroll: true)
                if bottom, menuView.clearsLastRowOnUp { rowToClearOnUp = target }
            } else if menuView.scrollRowToVisible(target), !bottom || !menuView.countsUpArrowOnLastPage {
                // Revealing the same row again does not start a new keyboard selection.
                keepsSelectionOnScroll = false
            }
            return
        }
        // An upward search can reveal a new row while visiting the disabled
        // tail. NSMenu checks both positions using the viewport before growth.
        let offscreen = bottom && selection != target && target.flatMap { menuView.rowScreenFrame($0) } == nil
        menuView.scrollToEdge(bottom: bottom)
        if let target {
            selectWithArrow(target, startingAt: bottom ? items.count - 1 : 0)
            if offscreen, let row = menuView.rowScreenFrame(target) {
                rowToClearOnUp = row.maxY - frame.minY > frame.maxY - top ? target : nil
            }
        } else {
            // With no enabled rows the native search runs all the way to the opposite edge.
            menuView.scrollToEdge(bottom: !bottom)
        }
    }

    /// Command-Down reveals the next separator before looking for an enabled
    /// row. Command-Up starts at the first row of the preceding group.
    func moveToAdjacentGroup(down: Bool, from startingRow: Int? = nil) {
        guard let selection = startingRow ?? selection else { return moveSelection(by: down ? 1 : -1) }
        let following = items[(selection + 1)...]
        let atEdge = down ? following.allSatisfy(\.isSeparator) : selection == 0
        guard !atEdge else { return }
        let start = if down {
            following.firstIndex(where: \.isSeparator)
        } else {
            items.split(whereSeparator: \.isSeparator)
                .last { $0.endIndex <= selection && $0.contains(where: \.isEnabled) }?.startIndex
        }
        guard let start, items[start...].contains(where: { !$0.isSeparator }) else {
            moveToEdge(bottom: down)
            return
        }
        if !items[start].isEnabled { menuView.scrollRowToVisible(start) }
        if let target = items[start...].firstIndex(where: \.isEnabled) {
            _ = menuView.revealArrowTarget(target, startingAt: min(start + 1, target))
            selectRow(target, keepingSelectionOnScroll: true)
        } else {
            // A disabled final group scrolls to the end. Only a selection still on this page can be cleared.
            let keep = keepsSelectionOnScroll || menuView.rowScreenFrame(selection) == nil
            menuView.scrollPastDisabledRows(down: true, keepingSelection: keep)
        }
    }

    func scrollWheelByEvent(_ event: NSEvent) -> Bool {
        toolTip.hide()
        guard event.phase != .began, event.phase != .cancelled, event.momentumPhase != .ended else {
            return false
        }
        let lineHeight = AlternativeMenuStyle.current.minimumRowHeight
        let distance = -event.scrollingDeltaY
        let movement: CGFloat
        if event.phase.isEmpty && event.momentumPhase.isEmpty {
            wheelScrollRemainder = 0
            // A fractional wheel tick still moves one full menu line.
            movement = distance.rounded(.awayFromZero) * lineHeight
        } else {
            // NSMenu consumes the accumulated motion once it exceeds 10 points.
            wheelScrollRemainder += distance
            guard abs(wheelScrollRemainder) > 10 else {
                return false
            }
            let count = (abs(wheelScrollRemainder) / lineHeight).rounded(.down)
            movement = copysign(max(1, count) * lineHeight, wheelScrollRemainder)
            wheelScrollRemainder = 0
        }

        let pointer = convertPoint(toScreen: event.locationInWindow)
        guard movement != 0, menuView.scrollWheel(by: movement) else {
            return false
        }
        selectRow(rowIndex(at: pointer))
        return true
    }

    func updateToolTip(for index: Int?) {
        guard let index, let text = items[index].toolTip, !text.isEmpty,
            let rowFrame = menuView.rowScreenFrame(index)
        else {
            toolTip.hide(resetDelay: false)
            return
        }
        toolTip.schedule(text, beside: self, rowFrame: rowFrame)
    }
}

private extension AlternativeMenuPanel {
    func selectWithArrow(_ index: Int, startingAt first: Int) {
        let onPage = menuView.revealArrowTarget(index, startingAt: first)
        selectRow(index, keepingSelectionOnScroll: onPage)
    }

    func clippedBottomPadding(in bounds: NSRect) -> CGFloat {
        guard acceptsKeyboard, !menuView.hasHeader, items.first?.isSeparator != true else { return 0 }
        let padding = AlternativeMenuStyle.current.padding
        // Constraining the proposed top edge clips trailing padding, not the menu's rows.
        return min(padding, max(0, anchorY + padding - bounds.maxY))
    }

    func fittedWidth(_ preferredWidth: CGFloat, screenWidth: CGFloat, availableWidth: CGFloat) -> CGFloat {
        // NSMenu caps the width at 60% of the display, in points.
        let limit = screenWidth * 0.6
        let nearestPoint = limit.rounded()
        // Match NSMenu's 1/8 pt tolerance: snap to the nearest integer when less than
        // 0.125 pt away (e.g. 613.95 becomes 614); otherwise round the limit down.
        let maximumWidth = abs(limit - nearestPoint) < 0.125 ? nearestPoint : floor(limit)
        return min(ceil(preferredWidth), maximumWidth, availableWidth)
    }

    func fitMenu(on screen: NSScreen, openingAt point: NSPoint? = nil, anchorsToFirstItem: Bool = false) {
        let bounds = menuBounds(on: screen)
        let previousFrame = frame
        let minimumBottom = bounds.minY + (anchorY <= screen.visibleFrame.minY ? AlternativeMenuStyle.current.padding : 0)
        let anchorBottom = min(max(anchorY, minimumBottom), bounds.maxY)
        let leadingSeparator = items.first?.isSeparator == true
        let leadingEdge: CGFloat
        let preferredWidth: CGFloat
        var top: CGFloat
        var bottom: CGFloat
        if let point {
            opensAbove = false
            leadingEdge = point.x
            preferredWidth = menuView.preferredWidth
            let topPadding: CGFloat
            if anchorsToFirstItem && menuView.hasHeader {
                topPadding = menuView.viewportTopInset
            } else {
                // NSMenu anchors its outer top edge at the point when the first item is a hidden separator.
                topPadding = !menuView.hasHeader && leadingSeparator ? 0 : AlternativeMenuStyle.current.padding
            }
            top = min(max(point.y + topPadding, bounds.minY), bounds.maxY)
            bottom = anchorBottom
        } else {
            leadingEdge = isRightToLeft ? previousFrame.maxX : previousFrame.minX
            preferredWidth = max(previousFrame.width, menuView.preferredWidth)
            top = min(previousFrame.maxY, bounds.maxY)
            bottom = max(previousFrame.minY, bounds.minY)
        }

        let preferredHeight = ceil(menuView.preferredHeight)
        let spaceBelow = top - bounds.minY
        let spaceAbove = bounds.maxY - anchorBottom
        let style = AlternativeMenuStyle.current
        let first = menuView.firstRowHeight
        // NSMenu uses the first row as its unit, even with mixed image heights.
        let fourRows = menuView.hasHeader ? menuView.viewportTopInset + style.minimumRowHeight * 4 : first * 4
        if !opensAbove, spaceBelow < min(preferredHeight, fourRows), spaceAbove > spaceBelow {
            opensAbove = true
            bottom = anchorBottom
        }
        if let point, !menuView.hasHeader, point.y - bounds.minY < first + style.padding {
            // NSMenu places short menus two rows above the lower inset,
            // omitting the top padding for a hidden leading separator.
            let twoRows = first * 2 + style.padding * (leadingSeparator ? 1 : 2)
            if preferredHeight <= twoRows {
                let proposedBottom = bounds.minY + twoRows - preferredHeight
                // A screen-sized preview can be clipped on either side.
                // Choose the side that leaves more of the menu visible.
                if bounds.maxY - proposedBottom >= point.y - bounds.minY {
                    opensAbove = true
                    bottom = proposedBottom
                } else if point.y >= bounds.minY {
                    opensAbove = false
                    top = min(point.y, bounds.maxY)
                }
            } else if twoRows > bounds.height {
                opensAbove = true
                bottom = bounds.minY
            }
        }
        // Keep the edge nearest the pointer fixed as the menu items change.
        let availableHeight = opensAbove ? bounds.maxY - bottom : top - bounds.minY
        // Even a clipped preview retains both menu insets. NSMenu keeps
        // the top edge fixed when less than that much space is available.
        let height = min(preferredHeight - clippedBottomPadding(in: bounds), max(availableHeight, 2 * style.padding))
        let width = fittedWidth(preferredWidth, screenWidth: screen.frame.width, availableWidth: bounds.width)
        let originX = isRightToLeft ? leadingEdge - width : leadingEdge
        let newFrame = NSRect(
            x: min(max(originX, bounds.minX), bounds.maxX - width),
            y: opensAbove ? min(bottom, bounds.maxY - height) : top - height,
            width: width,
            height: height
        )
        if point != nil || previousFrame != newFrame {
            setFrame(newFrame, display: point == nil && isVisible)
        }
    }

    func growMenuHeight(by distance: CGFloat) -> CGFloat {
        guard distance != 0, let screen else { return 0 }
        let oldFrame = frame
        let bounds = menuBounds(on: screen)
        let needed = ceil(menuView.preferredHeight) - clippedBottomPadding(in: bounds) - oldFrame.height
        guard needed > 0 else { return 0 }
        // Grow upward first. At the top of the screen, a bottom-anchored
        // popup can use the gap below it in either scroll direction.
        let above = min(max(0, distance), max(0, bounds.maxY - oldFrame.maxY))
        let below = min(abs(distance) - above, max(0, oldFrame.minY - bounds.minY))
        let growth = min(needed, above + below)
        guard growth > 0 else {
            return 0
        }
        toolTip.hide()
        var newFrame = oldFrame
        newFrame.origin.y -= below
        newFrame.size.height += growth
        setFrame(newFrame, display: true)
        menuView.layoutSubtreeIfNeeded()
        return frame.height - oldFrame.height
    }

    func menuBounds(on screen: NSScreen) -> NSRect {
        var bounds = screen.frame
        // NSMenu avoids the bottom Dock, but can overlap a side Dock and the menu bar.
        bounds.origin.y = screen.visibleFrame.minY
        bounds.size.height = screen.frame.maxY - bounds.minY
        let inset = AlternativeMenuStyle.current.screenEdgeInset
        return bounds.insetBy(dx: inset, dy: inset)
    }
}
