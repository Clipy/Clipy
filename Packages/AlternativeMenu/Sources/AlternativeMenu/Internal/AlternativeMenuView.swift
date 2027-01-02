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
    private var openingTop: CGFloat = 0
    let menuAccessibilityView = AlternativeMenuAccessibilityView()
    let hasHeader: Bool
    let viewportTopInset: CGFloat

    var fontMetrics = AlternativeMenuStyle.FontMetrics()
    var onActivateRow: ((Int) -> Void)?
    var onSelectRow: ((_ index: Int?, _ scroll: Bool) -> Void)?
    var onCancelMenu: (() -> Void)?
    var deferDeselectionForPreview: ((Int) -> Bool)?
    var growMenuHeightBy: ((CGFloat) -> CGFloat)?
    var selection: Int? { state.selection }
    var isKeyboardSelection: Bool { selection.map(state.keyboardRows.contains) ?? false }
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
    var preferredHeight: CGFloat { viewportTopInset + state.contentHeight }
    var firstRowHeight: CGFloat {
        // NSMenu uses the standard row height for a hidden leading separator.
        max(state.rows.first?.rowHeight ?? 0, fontMetrics.minimumHeight)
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
        state.setItems(items, selectedIndex: selectedIndex, metrics: fontMetrics, keyEquivalent: keyEquivalent)
        menuAccessibilityView.setRows(state.rows)
        if window?.isVisible == true {
            NSAccessibility.post(
                element: menuAccessibilityView,
                notification: .layoutChanged,
                userInfo: [.uiElements: [menuAccessibilityView]]
            )
        }
    }

    func layoutAndRevealSelection(opensAbove: Bool = false) {
        layoutSubtreeIfNeeded()
        state.scrollAvailability = scrollAvailability
        openingTop = window?.frame.maxY ?? 0
        // Above the anchor, NSMenu shows the last row in full if its
        // clipped portion is too small to trigger a down arrow.
        if opensAbove, maximumScrollOffset > AlternativeMenuStyle.current.padding, !scrollAvailability.canScrollDown {
            scrollMenuItems(to: maximumScrollOffset, allowingGrowth: false)
        }
        if let selection { scrollRowToVisible(selection) }
    }

    func setSelection(_ index: Int?, fromKeyboard: Bool = false) {
        if fromKeyboard, let index { state.rememberKeyboardMove(to: index) }
        guard state.selection != index else { return }
        state.selection = index
        if window?.isVisible == true {
            NSAccessibility.post(element: menuAccessibilityView, notification: .selectedChildrenChanged)
        }
    }

    func setExpandedRow(_ index: Int?) { expandedRow = index }

    func isInHeader(at windowPoint: NSPoint) -> Bool {
        let point = convert(windowPoint, from: nil)
        return hasHeader && bounds.contains(point) && point.y < viewportTopInset
    }

    func rowIndex(at windowPoint: NSPoint) -> Int? {
        let point = convert(windowPoint, from: nil)
        let position = point.y - viewportTopInset
        let availability = scrollAvailability
        guard bounds.contains(point), position >= 0,
            availability.edgeScrollDirection(at: position, viewportHeight: viewportHeight) == 0 else { return nil }
        let offset = state.offset
        // A partially visible row remains hittable just above the arrow's hover area.
        return state.rowIndex(atOffset: offset + position, before: offset + viewportHeight - availability.bottomInset)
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

    func checkSubmenuAnchor(afterGrowingFrom top: CGFloat, fromEnd: Bool) {
        state.checkSubmenuAnchor(afterGrowingFrom: top, fromEnd: fromEnd, bottom: visibleRowBounds(for: scrollAvailability).bottom)
    }

    /// NSMenu anchors to the full row behind the up arrow. A row entirely
    /// behind the down arrow has no anchor.
    func submenuAnchorFrame(_ index: Int) -> NSRect? {
        guard state.unanchoredRow != index, let window, let row = rowScreenFrame(index, clippedToViewport: false) else { return nil }
        let top = window.frame.maxY - (hasHeader ? viewportTopInset : 0)
        let bottom = window.frame.minY + scrollAvailability.bottomInset
        return row.minY < top && row.maxY > bottom ? row : nil
    }

    /// Tooltips anchor to the visible part of a row. AppKit
    /// reports its entire frame to accessibility, including offscreen portions.
    func rowScreenFrame(_ index: Int, clippedToViewport: Bool = true) -> NSRect? {
        guard let window, state.rows.indices.contains(index) else { return nil }
        let verticalRange = state.rows[index].verticalRange
        let offset = clippedToViewport ? state.offset : accessibilityRowOffset
        var top = verticalRange.lowerBound - offset
        var bottom = verticalRange.upperBound - offset
        if clippedToViewport {
            let availability = scrollAvailability
            top = max(top, availability.topInset)
            bottom = min(bottom, viewportHeight - availability.bottomInset)
        }
        guard bottom > top else { return nil }
        // NSMenu insets the highlight, but the row and its accessibility
        // frame extend all the way to the window's left and right edges.
        let rect = NSRect(x: bounds.minX, y: viewportTopInset + top, width: bounds.width, height: bottom - top)
        return window.convertToScreen(convert(rect, to: nil))
    }

    func edgeScrollDirection(at windowPoint: NSPoint) -> CGFloat {
        let point = convert(windowPoint, from: nil)
        guard bounds.contains(point), !hasHeader || point.y >= viewportTopInset else { return 0 }
        return scrollAvailability.edgeScrollDirection(at: point.y - viewportTopInset, viewportHeight: viewportHeight)
    }
}

// MARK: - Scrolling

extension AlternativeMenuView {
    @discardableResult
    func scrollMenuItems(by delta: CGFloat) -> Bool { scrollMenuItems(to: state.offset + delta) }

    func scrollAtEdge(_ direction: CGFloat, at pointer: NSPoint, firstTick: Bool) -> Int? {
        guard let window else { return nil }
        let style = AlternativeMenuStyle.current
        let oldHeight = viewportHeight
        let top = window.frame.maxY
        let moved = direction != 0 && scrollMenuItems(by: direction * style.minimumRowHeight)
        // Hover scrolling continues through the footer, even when the last row already fits.
        if moved, direction > 0 {
            state.downArrowThreshold = -style.padding
            state.scrollAvailability = scrollAvailability
        }
        let point = window.convertPoint(fromScreen: pointer)
        let growth = window.frame.maxY - top
        guard growth > 0, state.offset == 0 else { return rowIndex(at: point) }
        let position = convert(point, from: nil).y - viewportTopInset
        return state.rowAfterGrowing(at: position, from: oldHeight, by: growth, firstTick: firstTick)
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
        guard state.rows.indices.contains(index) else { return false }
        let availability = scrollAvailability
        let verticalRange = state.rows[index].verticalRange
        let (top, bottom) = visibleRowBounds(for: availability)
        let style = AlternativeMenuStyle.current
        let adjustment = state.wheelArrowAdjustment
        var hadUpArrow = availability.canScrollUp
        let moved: Bool
        // With the footer fully visible, NSMenu lets the up arrow overlap
        // the row by up to the height of the footer.
        let tolerance = state.offset == maximumScrollOffset ? style.padding : 0
        // An oversized row reveals its clipped leading edge first.
        if verticalRange.lowerBound < top - tolerance {
            let inset = max(availability.topInset, adjustment - topPadding)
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
            state.scrollAvailability = scrollAvailability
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

    private var upwardGrowth: CGFloat { (window?.frame.maxY ?? openingTop) - openingTop }

    // On the last page AppKit counts the up arrow only after the top
    // edge has moved up by more than one padded row.
    var countsUpArrowOnLastPage: Bool {
        let style = AlternativeMenuStyle.current
        return upwardGrowth > style.minimumRowHeight + 2 * style.padding
    }

    var clearsLastRowOnUp: Bool {
        state.clearsLastRowOnUp(viewportHeight: viewportHeight, growth: upwardGrowth, countsArrow: countsUpArrowOnLastPage)
    }

    /// Reveal the row and return whether it belongs to the page where the key
    /// was pressed. NSMenu can retain such selections even after they scroll out.
    func revealArrowTarget(_ index: Int, startingAt first: Int) -> Bool {
        let row = state.rows[index].verticalRange
        let style = AlternativeMenuStyle.current
        let offset = state.offset
        let (top, bottom) = visibleRowBounds(for: scrollAvailability)
        let ignoresArrow = offset == maximumScrollOffset && !countsUpArrowOnLastPage
        let start = ignoresArrow ? offset - style.padding : top
        // A search can start below the viewport after an accessibility
        // selection. Reveal the first skipped row before measuring growth.
        let skippingDisabledRows = first != index
        var edge = bottom
        if first < index, state.rows[first].verticalRange.lowerBound >= bottom {
            scrollRowToVisible(first)
            edge = visibleRowBounds(for: scrollAvailability).bottom
        }
        while skippingDisabledRows, let step = state.nextScrollStep(before: index, below: edge) {
            guard scrollRowToVisible(step, skippingDisabledRows: true), step < index - 1 else { break }
            let next = visibleRowBounds(for: scrollAvailability).bottom
            guard next > edge else { break }
            edge = next
        }
        let moved = scrollRowToVisible(index, skippingDisabledRows: skippingDisabledRows)
        if !moved, row.upperBound == state.offset + viewportHeight, index != state.lastRowIndex {
            return true
        }
        // Growing the panel without moving its rows extends the same page.
        return state.offset == offset || (row.lowerBound < bottom && row.upperBound > start)
    }

    func scrollPastDisabledRows(down: Bool, keepingSelection: Bool) {
        guard let selection else { return }
        let previousPage = currentPage
        if down, let last = state.lastRowIndex, last > selection {
            _ = revealArrowTarget(last, startingAt: selection + 1)
        } else {
            scrollToEdge(bottom: down)
        }
        let moved = previousPage != currentPage
        let row = state.rows[selection].verticalRange
        let (top, bottom) = visibleRowBounds(for: scrollAvailability)
        if moved, row.upperBound <= top || row.upperBound >= bottom { state.unanchoredRow = selection }
        guard !keepingSelection else { return }
        // Down on an unchanged last page can keep an accessibility selection
        // just above the menu, even though the row is outside the viewport.
        let distanceAbove = previousPage.lowerBound - row.upperBound
        if down, !moved, (0...AlternativeMenuStyle.current.minimumRowHeight).contains(distanceAbove) { return }
        // NSMenu checks the selection before the last disabled row and
        // bottom padding finish scrolling into view.
        let above = row.upperBound <= top && (!down || row.lowerBound + state.lastRowHeightWithPadding <= top)
        if !row.overlaps(previousPage) || (moved && (above || row.upperBound >= bottom)),
            deferDeselectionForPreview?(selection) != true {
            setSelection(nil)
        }
    }

    // Discard the previous offset without growing a newly fitted menu.
    func resetScrollPosition() { scrollMenuItems(to: 0, allowingGrowth: false) }

    @discardableResult
    func scrollToEdge(bottom: Bool) -> Bool { scrollMenuItems(to: bottom ? maximumScrollOffset : 0) }

    private var scrollAvailability: AlternativeMenuScrollAvailability {
        state.scrollAvailability(viewportHeight: viewportHeight, topPadding: topPadding)
    }

    // Only the top padding belongs to the page. A fixed header hides rows.
    private var topPadding: CGFloat { hasHeader ? 0 : viewportTopInset }

    private var viewportHeight: CGFloat { max(0, bounds.height - viewportTopInset) }

    private var currentPage: Range<CGFloat> {
        let offset = state.offset
        return (offset - topPadding)..<(offset + viewportHeight)
    }

    private var maximumScrollOffset: CGFloat { max(0, state.contentHeight - viewportHeight) }

    private func visibleRowBounds(for availability: AlternativeMenuScrollAvailability) -> (top: CGFloat, bottom: CGFloat) {
        let offset = state.offset
        return (offset + availability.topInset, offset + viewportHeight - availability.bottomInset)
    }

    @discardableResult
    private func scrollMenuItems(to offset: CGFloat, fromWheel: Bool = false, allowingGrowth: Bool = true) -> Bool {
        guard let scrollView = state.scrollView, let document = scrollView.documentView else { return false }
        // SwiftUI can discard a repeated geometry value during End–Home–End.
        // Draw the arrows and mask from the same final bounds used for hit testing.
        defer { state.scrollAvailability = scrollAvailability }
        let clip = scrollView.contentView
        let availability = scrollAvailability
        let start = state.offset
        // Page Up and wheel ticks at the top leave the next adjustment
        // intact. A visible arrow or a negative offset still needs resetting.
        if offset < 0, start == 0, !availability.canScrollUp {
            return false
        }
        // A wheel tick or a visible arrow can reveal the footer even when
        // all rows fit. Check before growing the panel so a scroll already
        // in progress can still use the remaining footer space.
        let padding = AlternativeMenuStyle.current.padding
        let onlyFooterClipped = maximumScrollOffset <= padding
        if !fromWheel, onlyFooterClipped, !availability.canScrollDown, start == 0, offset > 0 {
            return false
        }
        // When reversing past the first row, only the wheel counts a full
        // arrow. Keyboard navigation excludes the menu padding even with a header.
        let line = AlternativeMenuStyle.current.minimumRowHeight
        let arrow = fromWheel ? line : min(availability.topInset, line - padding)
        // When only the two padding insets overflow, reversing from the footer
        // moves the panel by the full arrow after growing to fit the last row.
        let reversesAtFooter = fromWheel && offset < 0 && start == maximumScrollOffset && start <= 2 * padding
        let target = reversesAtFooter ? -line : max(-arrow, min(offset, maximumScrollOffset))
        let finishesScroll = offset > start && availability.canScrollDown
        let needsGrowth = allowingGrowth && (max(0, target) != start || finishesScroll)
        // Only upward growth moves rows past the pointer. Growing into
        // space below the window leaves the document's top edge fixed.
        let top = window?.frame.maxY ?? 0
        let distance = state.growthDistance(
            by: offset - start, clamped: target - start, maximum: maximumScrollOffset, fromWheel: fromWheel
        )
        let growth = needsGrowth ? growMenuHeightBy?(distance) ?? 0 : 0
        let growthAbove = growth > 0 ? max(0, (window?.frame.maxY ?? top) - top) : 0
        var documentOffset = max(0, target) - growthAbove
        let adjustment = state.wheelArrowAdjustment
        let addsUpArrow = adjustment > 0 && offset > start && maximumScrollOffset > 0 && (fromWheel || documentOffset > padding)
        if fromWheel {
            documentOffset = state.wheelOffset(
                documentOffset, from: start, requested: offset, maximum: maximumScrollOffset,
                growth: (above: growthAbove, below: growth - growthAbove)
            )
        } else {
            state.wheelArrowAdjustment = 0
            // NSMenu keeps the first row in place when the initial scroll
            // would only consume the menu's top padding.
            if !onlyFooterClipped, state.offset == 0, documentOffset <= padding {
                documentOffset = 0
            }
            documentOffset = max(0, min(documentOffset, maximumScrollOffset))
            if addsUpArrow, documentOffset > 0 {
                documentOffset -= adjustment
            }
        }
        // NSMenu can hide the up arrow while growing, then show it on the
        // next scroll even when the rows stay put or move into the padding.
        if state.wheelArrowAdjustment > 0 {
            state.upArrowOverride = false
        } else {
            state.upArrowOverride = addsUpArrow ? true : nil
        }
        let delta = documentOffset - state.offset
        guard delta != 0 else {
            // A wheel event can leave the arrow covering a fully scrolled
            // last row. Hover and keyboard scrolling still consume it.
            if !fromWheel, documentOffset == maximumScrollOffset { state.downArrowThreshold = nil }
            return growth > 0 || availability != scrollAvailability
        }
        var origin = clip.bounds.origin
        origin.y += document.isFlipped ? delta : -delta
        // Constraining the origin a second time would truncate the arrow adjustment.
        let targetOrigin = fromWheel || addsUpArrow ? origin : clip.constrainBoundsRect(NSRect(origin: origin, size: clip.bounds.size)).origin
        guard targetOrigin != clip.bounds.origin else { return growth > 0 }
        if documentOffset == 0 {
            // Wheeling back across a visible up arrow exposes the footer.
            // A snap within the top padding only counts actual rows.
            let wheelThreshold: CGFloat = availability.canScrollUp && offset <= 0 ? -padding : 0
            state.downArrowThreshold = fromWheel ? wheelThreshold : padding
        } else if !fromWheel {
            state.downArrowThreshold = nil
        }
        state.retainKeyboardRows(scrollingTo: documentOffset, viewportHeight: viewportHeight, topPadding: topPadding)
        clip.scroll(to: targetOrigin)
        scrollView.reflectScrolledClipView(clip)
        return true
    }
}
