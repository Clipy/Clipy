//
//  AlternativeMenuView.swift
//  AlternativeMenu
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import SwiftUI

/// Hosts SwiftUI content while exposing row geometry to the panel.
final class AlternativeMenuView: NSView {
    private let state: AlternativeMenuViewState
    private let minimumWidth: CGFloat
    private var openingViewportHeight: CGFloat = 0
    private var wheelArrowAdjustment: CGFloat = 0
    let menuAccessibilityView = AlternativeMenuAccessibilityView()
    let hasHeader: Bool
    let viewportTopInset: CGFloat

    var onActivateRow: ((Int) -> Void)?
    var onSelectRow: ((_ index: Int?, _ scroll: Bool) -> Void)?
    var onCancelMenu: (() -> Void)?
    var growMenuHeightBy: ((CGFloat) -> CGFloat)?
    var selection: Int? { state.selection }
    var hidesSelection: Bool {
        get { state.hidesSelection }
        set { state.hidesSelection = newValue }
    }
    var isSelectionEmphasized: Bool {
        get { state.isSelectionEmphasized }
        set { state.isSelectionEmphasized = newValue }
    }
    private(set) var expandedRow: Int?
    var preferredWidth: CGFloat {
        max(minimumWidth, state.contentWidth + AlternativeMenuStyle.current.padding * 2)
    }
    var preferredHeight: CGFloat {
        viewportTopInset + state.contentHeight
    }
    var firstRowHeight: CGFloat {
        // NSMenu uses the standard row height for a hidden leading separator.
        max(state.rows.first?.rowHeight ?? 0, AlternativeMenuStyle.current.minimumRowHeight)
    }

    nonisolated override var isFlipped: Bool { true }

    init(header: AlternativeMenuHeader?, minimumSymbolColumnWidth: CGFloat = 0) {
        self.state = AlternativeMenuViewState(minimumSymbolColumnWidth: minimumSymbolColumnWidth)
        self.hasHeader = header != nil
        self.viewportTopInset = header?.height ?? AlternativeMenuStyle.current.padding
        self.minimumWidth = header?.minimumWidth ?? 0
        super.init(frame: .zero)
        menuAccessibilityView.menuView = self
        let content = AlternativeMenuRoot(state: state, header: header, menuAccessibilityView: menuAccessibilityView)
        let hostingView = NSHostingView(rootView: content)
        hostingView.sizingOptions = []
        hostingView.frame = bounds
        hostingView.autoresizingMask = [.width, .height]
        addSubview(hostingView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

    func setRows(
        _ items: [AlternativeMenuItem],
        selectedIndex: Int?,
        keyEquivalent: (Int) -> AlternativeMenuKeyEquivalent.Display? = { _ in nil }
    ) {
        expandedRow = nil
        wheelArrowAdjustment = 0
        var accumulatedHeight: CGFloat = 0
        let lastVisibleItemIndex = items.lastIndex { !$0.isSeparator } ?? -1
        let rows = items.enumerated().map { index, item in
            // Keep original indices for selection, shortcuts, and accessibility while
            // omitting edge separators and all but the first separator in each run.
            let hidesSeparator = item.isSeparator && (index == 0 || items[index - 1].isSeparator || index > lastVisibleItemIndex)
            let row = AlternativeMenuRowData(
                item: item,
                verticalOffset: accumulatedHeight,
                keyEquivalent: keyEquivalent(index),
                hidesSeparator: hidesSeparator
            )
            accumulatedHeight = row.verticalRange.upperBound
            return row
        }
        state.setRows(rows)
        state.selection = selectedIndex
        state.hidesSelection = false
        state.isSelectionEmphasized = true
        menuAccessibilityView.setRows(state.rows)
        if window?.isVisible == true {
            NSAccessibility.post(
                element: menuAccessibilityView,
                notification: .layoutChanged,
                userInfo: [.uiElements: [menuAccessibilityView]]
            )
        }
    }

    func layoutAndRevealSelection() {
        layoutSubtreeIfNeeded()
        openingViewportHeight = viewportHeight
        if let selection {
            scrollRowToVisible(selection)
        }
    }

    func setSelection(_ index: Int?) {
        guard state.selection != index else {
            return
        }
        state.selection = index
        if window?.isVisible == true {
            NSAccessibility.post(element: menuAccessibilityView, notification: .selectedChildrenChanged)
        }
    }

    func setExpandedRow(_ index: Int?) {
        expandedRow = index
    }

    func isInHeader(at windowPoint: NSPoint) -> Bool {
        let point = convert(windowPoint, from: nil)
        return hasHeader && bounds.contains(point) && point.y < viewportTopInset
    }

    func rowIndex(at windowPoint: NSPoint) -> Int? {
        guard let viewportPosition = viewportPosition(at: windowPoint),
            edgeScrollDirection(at: windowPoint) == 0
        else {
            return nil
        }
        return state.rowIndex(atOffset: state.offset + viewportPosition)
    }

    // When the down arrow fills the entire panel, NSMenu still reports
    // the clipped row relative to the full height of the arrow.
    private var accessibilityRowOffset: CGFloat {
        state.offset + max(0, scrollAvailability.bottomInset - bounds.height)
    }

    /// NSMenu hit-tests full accessibility frames, including scrolled-out rows.
    func accessibilityRowIndex(at windowPoint: NSPoint) -> Int? {
        let point = convert(windowPoint, from: nil)
        guard (bounds.minX..<bounds.maxX).contains(point.x), !isInHeader(at: windowPoint) else {
            return nil
        }
        // Screen rectangles include their bottom edge, which ends a row in this flipped view.
        let offset = accessibilityRowOffset + point.y - viewportTopInset
        return state.rowIndex(atOffset: offset.nextDown)
    }

    /// Tooltips and child panels anchor to the visible part of a row. AppKit
    /// reports its entire frame to accessibility, including offscreen portions.
    func rowScreenFrame(_ index: Int, clippedToViewport: Bool = true) -> NSRect? {
        guard let window, state.rows.indices.contains(index) else {
            return nil
        }
        let verticalRange = state.rows[index].verticalRange
        let offset = clippedToViewport ? state.offset : accessibilityRowOffset
        var top = verticalRange.lowerBound - offset
        var bottom = verticalRange.upperBound - offset
        if clippedToViewport {
            let availability = scrollAvailability
            top = max(top, availability.topInset)
            bottom = min(bottom, viewportHeight - availability.bottomInset)
        }
        guard bottom > top else {
            return nil
        }
        // NSMenu insets the highlight, but the row and its accessibility
        // frame extend all the way to the window's left and right edges.
        let rect = NSRect(
            x: bounds.minX,
            y: viewportTopInset + top,
            width: bounds.width,
            height: bottom - top
        )
        return window.convertToScreen(convert(rect, to: nil))
    }

    func edgeScrollDirection(at windowPoint: NSPoint) -> CGFloat {
        let point = convert(windowPoint, from: nil)
        guard bounds.contains(point), !hasHeader || point.y >= viewportTopInset else {
            return 0
        }
        let viewportPosition = point.y - viewportTopInset
        let availability = scrollAvailability
        if availability.canScrollUp, viewportPosition < availability.topInset {
            return -1
        }
        if viewportPosition >= viewportHeight - availability.bottomInset {
            return 1
        }
        return 0
    }
}

// MARK: - Scrolling

extension AlternativeMenuView {
    @discardableResult
    func scrollMenuItems(by delta: CGFloat) -> Bool {
        scrollMenuItems(to: state.offset + delta)
    }

    func scrollWheel(by delta: CGFloat) -> Bool {
        scrollMenuItems(to: state.offset + delta, fromWheel: true)
    }

    func scrollPage(down: Bool) -> Int? {
        let indicatorHeight = AlternativeMenuStyle.current.minimumRowHeight
        let currentAvailability = scrollAvailability
        let pageHeight = max(0, viewportHeight - currentAvailability.topInset - currentAvailability.bottomInset)
        let pageOffset = down ? pageHeight : -pageHeight
        let currentTop = state.offset + currentAvailability.topInset
        let hasAdjacentPage = down ? currentAvailability.canScrollDown : currentAvailability.canScrollUp
        let initialTopPadding = !hasHeader && !currentAvailability.canScrollUp ? viewportTopInset : 0
        // Native menus target a row one line inside the next page, even if
        // that row cannot be selected. Scroll it into view before returning it.
        // The initial native viewport includes the padding outside our headerless ScrollView.
        let targetPosition = down
            ? currentTop + pageHeight * 2 - indicatorHeight + initialTopPadding
            : currentTop - pageHeight + indicatorHeight
        if hasAdjacentPage, pageHeight > indicatorHeight,
            let target = state.rowIndex(atOffset: targetPosition) {
            scrollRowToVisible(target)
            return target
        }
        let pageMoved = scrollMenuItems(by: pageOffset)
        let availability = scrollAvailability
        let (top, bottom) = visibleRowBounds(for: availability)
        guard top < bottom else {
            return nil
        }
        let visible = top..<bottom
        let isVisible: (AlternativeMenuRowData) -> Bool = {
            $0.kind == .item && $0.verticalRange.overlaps(visible)
        }
        let target = down ? state.rows.lastIndex(where: isVisible) : state.rows.firstIndex(where: isVisible)
        // A page that already reached an edge of an oversized row must
        // not immediately reveal the opposite edge in the same key press.
        if let target, !pageMoved || state.rows[target].rowHeight <= pageHeight {
            scrollRowToVisible(target)
        }
        return target
    }

    @discardableResult
    func scrollRowToVisible(_ index: Int, skippingDisabledRows: Bool = false) -> Bool {
        guard state.rows.indices.contains(index) else {
            return false
        }
        let availability = scrollAvailability
        let verticalRange = state.rows[index].verticalRange
        let (top, bottom) = visibleRowBounds(for: availability)
        let style = AlternativeMenuStyle.current
        let adjustment = wheelArrowAdjustment
        var hadUpArrow = availability.canScrollUp
        let moved: Bool
        // If a row is taller than the viewport, NSMenu reveals its clipped
        // leading edge first, or the trailing edge when the top is visible.
        if verticalRange.lowerBound < top {
            let inset = max(availability.topInset, adjustment - (hasHeader ? 0 : viewportTopInset))
            moved = scrollMenuItems(to: verticalRange.lowerBound - inset)
        } else if verticalRange.upperBound > bottom {
            let distance = verticalRange.upperBound - bottom
            // NSMenu evaluates the footer one step at a time when navigating
            // past disabled rows. Only the final step can include the footer.
            let remaining = state.contentHeight - style.padding - verticalRange.upperBound
            let finalStep = skippingDisabledRows ? min(distance, state.rows[index].rowHeight) : distance
            let footer = finalStep >= remaining ? style.padding : 0
            moved = scrollMenuItems(by: distance + footer)
            if skippingDisabledRows, state.offset - finalStep - footer > style.padding {
                hadUpArrow = true
            }
        } else {
            return false
        }
        if moved {
            // At the top NSMenu tolerates one inset of clipped row content.
            // When both positions have an up arrow it also counts that space.
            let arrow = hadUpArrow && state.offset > 0 ? style.minimumRowHeight : adjustment
            state.downArrowThreshold = style.padding + arrow
        }
        return moved
    }

    /// A change to the scroll arrows makes NSMenu recheck the stationary
    /// pointer, even before the first mouse-moved event. With the same
    /// arrows it keeps the requested accessibility selection instead.
    func revealAccessibilityRow(_ index: Int, pointer: NSPoint?) -> (moved: Bool, tracksPointer: Bool) {
        func hoveredRow() -> Int? {
            guard let pointer, let window else { return nil }
            return rowIndex(at: window.convertPoint(fromScreen: pointer))
        }
        let wasOverRow = hoveredRow() != nil
        let previousHeight = viewportHeight
        let previousArrows = scrollAvailability
        let moved = scrollRowToVisible(index)
        guard moved, previousArrows != scrollAvailability else {
            return (moved, false)
        }
        let row = hoveredRow()
        // A short scroll can leave the same item under the pointer.
        guard wasOverRow || row != nil else { return (true, false) }
        // When revealing the last item NSMenu hit-tests the scrolled rows
        // within the previous viewport height, before including any growth.
        if let row, state.rows[index].verticalRange.upperBound == state.contentHeight - AlternativeMenuStyle.current.padding {
            return (true, state.rows[row].verticalRange.lowerBound < state.offset + previousHeight)
        }
        return (true, true)
    }

    /// Reveal the row and return whether it belongs to the page where the key
    /// was pressed. NSMenu can retain such selections even after they scroll out.
    func revealArrowTarget(_ index: Int, skippingDisabledRows: Bool) -> Bool {
        let row = state.rows[index].verticalRange
        let style = AlternativeMenuStyle.current
        let offset = state.offset
        let (top, bottom) = visibleRowBounds(for: scrollAvailability)
        // On the last page AppKit counts the up arrow only after the panel
        // has grown by more than one padded row.
        let growth = viewportHeight - openingViewportHeight
        let ignoresArrow = offset == maximumScrollOffset && growth <= style.minimumRowHeight + 2 * style.padding
        let start = ignoresArrow ? offset - style.padding : top
        // The last disabled row can remove the down arrow and expose the
        // target in its place. Only that step needs a separate scroll.
        let remaining = state.contentHeight - style.padding - row.lowerBound
        if skippingDisabledRows, index > 0, row.lowerBound > bottom,
           remaining <= 2 * style.minimumRowHeight + style.padding {
            scrollRowToVisible(index - 1, skippingDisabledRows: true)
        }
        let moved = scrollRowToVisible(index, skippingDisabledRows: skippingDisabledRows)
        if !moved, row.upperBound == state.offset + viewportHeight {
            return true
        }
        // Growing the panel without moving its rows extends the same page.
        return state.offset == offset || (row.lowerBound < bottom && row.upperBound > start)
    }

    func scrollPastDisabledRows(down: Bool, keepingSelection: Bool) {
        let moved = scrollMenuItems(to: down ? maximumScrollOffset : 0)
        guard !keepingSelection, let selection else {
            return
        }
        let row = state.rows[selection].verticalRange
        let (top, bottom) = visibleRowBounds(for: scrollAvailability)
        // Without scrolling, even a partially clipped accessibility selection
        // stays selected as long as some part of it intersects the window.
        let outside = moved
            ? row.upperBound <= top || row.upperBound >= bottom
            : row.upperBound <= state.offset - viewportTopInset || row.lowerBound >= state.offset + viewportHeight
        if outside {
            setSelection(nil)
        }
    }

    func resetScrollPosition() {
        scrollMenuItems(to: 0)
    }

    func scrollToEnd() {
        scrollMenuItems(to: maximumScrollOffset)
    }

    private var scrollAvailability: AlternativeMenuScrollAvailability {
        state.scrollAvailability(viewportHeight: viewportHeight, topPadding: hasHeader ? 0 : viewportTopInset)
    }

    private var viewportHeight: CGFloat {
        max(0, bounds.height - viewportTopInset)
    }

    private var maximumScrollOffset: CGFloat {
        let overflow = state.contentHeight - viewportHeight
        // A clipped footer alone must not scroll the first row beneath an up arrow.
        return overflow <= AlternativeMenuStyle.current.padding ? 0 : overflow
    }

    private func visibleRowBounds(for availability: AlternativeMenuScrollAvailability) -> (top: CGFloat, bottom: CGFloat) {
        let offset = state.offset
        return (offset + availability.topInset, offset + viewportHeight - availability.bottomInset)
    }

    private func viewportPosition(at windowPoint: NSPoint) -> CGFloat? {
        let point = convert(windowPoint, from: nil)
        let yInList = point.y - viewportTopInset
        guard bounds.contains(point), yInList >= 0 else {
            return nil
        }
        return yInList
    }

    /// NSMenu counts the top arrow once when a wheel tick both grows the
    /// window and scrolls its rows. Apply the adjustment after clamping the
    /// next scroll, including a keyboard or accessibility request.
    private func wheelOffset(_ offset: CGFloat, requested: CGFloat, growth: CGFloat) -> CGFloat {
        let style = AlternativeMenuStyle.current
        let adjustment = wheelArrowAdjustment
        wheelArrowAdjustment = 0
        let maximum = maximumScrollOffset
        // NSMenu snaps to the footer before accounting for the previous
        // arrow. A full line of correction can extend into the top padding.
        let reachesEnd = requested > state.offset && maximum - offset <= 2 * style.padding
        if reachesEnd, maximum <= style.minimumRowHeight - style.padding {
            return maximum
        }
        let position = offset - adjustment
        if !reachesEnd, position <= style.padding {
            // Returning to the top hides the arrow. It occupies the first
            // line again on the way down unless the gesture overshot it.
            if requested < state.offset, requested - adjustment + style.minimumRowHeight > 2 * style.padding {
                wheelArrowAdjustment = style.minimumRowHeight
            }
            return 0
        }
        if growth >= style.minimumRowHeight + style.padding {
            wheelArrowAdjustment = style.minimumRowHeight
        }
        return reachesEnd ? maximum - adjustment : position + wheelArrowAdjustment
    }

    @discardableResult
    private func scrollMenuItems(to offset: CGFloat, fromWheel: Bool = false) -> Bool {
        guard let scrollView = state.scrollView, let document = scrollView.documentView else {
            return false
        }
        let clip = scrollView.contentView
        let availability = scrollAvailability
        // Page Up and wheel ticks at the top leave the next adjustment
        // intact. A visible arrow or a negative offset still needs resetting.
        if offset < 0, state.offset == 0, !availability.canScrollUp {
            return false
        }
        // When reversing past the first row, NSMenu grows a bottom-anchored
        // menu by at most the remaining scroll distance plus the up arrow.
        // Wheel ticks include the full line, even over the top padding.
        let arrow = fromWheel ? AlternativeMenuStyle.current.minimumRowHeight : availability.topInset
        let target = max(-arrow, min(offset, maximumScrollOffset))
        let needsMovement = max(0, target) != state.offset
        // Only upward growth moves rows past the pointer. Growing into
        // space below the window leaves the document's top edge fixed.
        let top = window?.frame.maxY ?? 0
        let growth = needsMovement ? growMenuHeightBy?(target - state.offset) ?? 0 : 0
        let growthAbove = growth > 0 ? max(0, (window?.frame.maxY ?? top) - top) : 0
        var documentOffset = max(0, target) - growthAbove
        let adjustment = wheelArrowAdjustment
        let addsUpArrow = adjustment > 0 && offset > state.offset && (fromWheel || documentOffset > AlternativeMenuStyle.current.padding)
        if fromWheel {
            documentOffset = wheelOffset(documentOffset, requested: offset, growth: growthAbove)
        } else {
            wheelArrowAdjustment = 0
            // NSMenu keeps the first row in place when the initial scroll
            // would only consume the menu's top padding.
            if state.offset == 0, documentOffset <= AlternativeMenuStyle.current.padding {
                documentOffset = 0
            }
            documentOffset = max(0, min(documentOffset, maximumScrollOffset))
            if addsUpArrow, documentOffset > 0 {
                documentOffset -= adjustment
            }
        }
        // NSMenu can hide the up arrow while growing, then show it on the
        // next scroll even when the rows stay put or move into the padding.
        if wheelArrowAdjustment > 0 {
            state.upArrowOverride = false
        } else {
            state.upArrowOverride = addsUpArrow ? true : nil
        }
        let delta = documentOffset - state.offset
        guard delta != 0 else {
            return growth > 0 || availability.canScrollUp != scrollAvailability.canScrollUp
        }
        var origin = clip.bounds.origin
        origin.y += document.isFlipped ? delta : -delta
        // Constraining the origin a second time would truncate the arrow adjustment.
        let targetOrigin = fromWheel || addsUpArrow ? origin : clip.constrainBoundsRect(NSRect(origin: origin, size: clip.bounds.size)).origin
        guard targetOrigin != clip.bounds.origin else {
            return growth > 0
        }
        // Home and Page Up can reach the top before an enabled row is found.
        // A subsequent selection that is already visible won't scroll again.
        state.downArrowThreshold = !fromWheel && documentOffset == 0 ? AlternativeMenuStyle.current.padding : nil
        clip.scroll(to: targetOrigin)
        scrollView.reflectScrolledClipView(clip)
        return true
    }
}
