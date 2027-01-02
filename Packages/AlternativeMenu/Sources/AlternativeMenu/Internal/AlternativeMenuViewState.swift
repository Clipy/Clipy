//
//  AlternativeMenuViewState.swift
//  AlternativeMenu
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import Observation

/// Shares menu presentation state and derived layout values between AppKit and SwiftUI.
@MainActor
@Observable
final class AlternativeMenuViewState {
    private static let maximumBitmapToSymbolWidthRatio: CGFloat = 1.5
    private static let maximumBitmapWidthDifference: CGFloat = 5
    private let minimumSymbolColumnWidth: CGFloat
    private(set) var rows: [AlternativeMenuRowData] = []
    private(set) var keyColumnWidth: CGFloat = 0
    private(set) var modifierColumnWidth: CGFloat = 0
    private(set) var trailingColumnWidth: CGFloat = 0
    private(set) var iconWidths: [CGFloat] = []
    private(set) var contentWidth: CGFloat = 0
    var selection: Int? {
        didSet {
            if selection != nil { unanchoredRow = nil }
        }
    }
    // Scrolling a row behind an arrow can invalidate its submenu anchor
    // independently of whether the keyboard highlight is retained.
    @ObservationIgnored var unanchoredRow: Int?
    @ObservationIgnored private(set) var keyboardRows = IndexSet()
    var isSelectionEmphasized = true
    var hidesSelection = false
    // A wheel adjustment can change the up arrow without moving the rows.
    @ObservationIgnored var wheelArrowAdjustment: CGFloat = 0
    @ObservationIgnored var upArrowOverride: Bool?
    @ObservationIgnored var downArrowThreshold: CGFloat?
    var scrollAvailability = AlternativeMenuScrollAvailability(offset: 0, contentHeight: 0, viewportHeight: 0, topPadding: 0)
    @ObservationIgnored
    weak var scrollView: NSScrollView?

    var highlightedRowIndex: Int? {
        hidesSelection ? nil : selection
    }
    var highlightedRow: AlternativeMenuRowData? {
        guard let index = highlightedRowIndex,
            rows.indices.contains(index)
        else {
            return nil
        }
        return rows[index]
    }
    var contentHeight: CGFloat {
        (rows.last?.verticalRange.upperBound ?? 0) + AlternativeMenuStyle.current.padding
    }
    var lastRowIndex: Int? {
        rows.lastIndex { $0.rowHeight > 0 }
    }
    var lastRowHeightWithPadding: CGFloat {
        (lastRowIndex.map { rows[$0].rowHeight } ?? 0) + AlternativeMenuStyle.current.padding
    }
    var offset: CGFloat {
        guard let scrollView, let document = scrollView.documentView else {
            return 0
        }
        let visible = scrollView.documentVisibleRect
        // Wheel adjustments can temporarily move the first row into the top padding.
        return document.isFlipped ? visible.minY - document.bounds.minY : document.bounds.maxY - visible.maxY
    }

    init(minimumSymbolColumnWidth: CGFloat = 0) {
        precondition(
            minimumSymbolColumnWidth.isFinite && minimumSymbolColumnWidth >= 0,
            "The symbol column minimum width must be finite and nonnegative."
        )
        self.minimumSymbolColumnWidth = minimumSymbolColumnWidth
    }

    func rememberKeyboardMove(to index: Int) {
        // On the same page NSMenu remembers both ends of a keyboard move,
        // even if accessibility later selects a different row and comes back.
        if let selection { keyboardRows.insert(selection) }
        keyboardRows.insert(index)
    }

    func retainKeyboardRows(scrollingTo destination: CGFloat, viewportHeight: CGFloat, topPadding: CGFloat) {
        guard !keyboardRows.isEmpty else { return }
        // A row must intersect the window both before and after the scroll.
        // NSMenu counts the parts underneath the scroll arrows as well.
        let origin = offset
        let top = max(origin, destination) - topPadding
        let bottom = min(origin, destination) + viewportHeight
        for index in keyboardRows {
            let row = rows[index].verticalRange
            if row.upperBound <= top || row.lowerBound >= bottom {
                keyboardRows.remove(index)
            }
        }
    }

    func setItems(
        _ items: [AlternativeMenuItem],
        selectedIndex: Int?,
        metrics: AlternativeMenuStyle.FontMetrics,
        keyEquivalent: (Int) -> AlternativeMenuKeyEquivalent.Display?
    ) {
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
                hidesSeparator: hidesSeparator,
                metrics: metrics
            )
            accumulatedHeight = row.verticalRange.upperBound
            return row
        }
        setRows(rows)
        selection = selectedIndex
        hidesSelection = false
        isSelectionEmphasized = true
    }

    func setRows(_ rows: [AlternativeMenuRowData]) {
        keyboardRows.removeAll()
        unanchoredRow = nil
        wheelArrowAdjustment = 0
        upArrowOverride = nil
        downArrowThreshold = AlternativeMenuStyle.current.padding
        let keyColumnWidth = rows.lazy.map(\.keyEquivalent).filter(\.usesSharedKeyColumn).map(\.keyWidth).max() ?? 0
        let modifierColumnWidth = rows.lazy.map(\.keyEquivalent.modifierColumnWidth).max() ?? 0
        let trailingColumnWidth = rows.lazy.map(\.trailingWidth).max() ?? 0
        var imageColumnWidth = rows.lazy.filter(\.isSymbolImage).map(\.imageLayoutSize.width).max() ?? 0
        let bitmapWidths = rows.lazy.filter { !$0.isSymbolImage }.compactMap { $0.image?.size.width }
        if let maximum = bitmapWidths.max(), let minimum = bitmapWidths.min(),
            maximum <= imageColumnWidth * Self.maximumBitmapToSymbolWidthRatio,
            maximum - minimum <= Self.maximumBitmapWidthDifference {
            // Native menus share similarly sized bitmaps with symbols, but leave larger thumbnails independent.
            imageColumnWidth = max(imageColumnWidth, maximum)
        }
        let symbolColumnWidth = max(minimumSymbolColumnWidth, imageColumnWidth)
        let measuredSymbolColumnWidth: CGFloat
        if #available(macOS 27, *), !rows.contains(where: { $0.kind != .header && $0.isSymbolImage }) {
            // A symbol confined to section headers no longer widens imageless rows.
            measuredSymbolColumnWidth = minimumSymbolColumnWidth
        } else {
            measuredSymbolColumnWidth = symbolColumnWidth
        }
        var iconWidths = Array(repeating: CGFloat.zero, count: rows.count)
        var start = 0
        for end in rows.indices where rows[end].kind == .separator || rows[end].kind == .header || end == rows.count - 1 {
            // A header ends the preceding group; the next row starts a new one.
            let group = start...end
            let indentsImagelessRows: Bool
            if #available(macOS 27, *) {
                // Native menus require a strict majority of symbol-bearing items in each group.
                // Disabled items count; headers and separators do not.
                let items = rows[group].filter { $0.kind != .header && $0.kind != .separator }
                indentsImagelessRows = items.filter(\.isSymbolImage).count > items.count / 2
            } else {
                indentsImagelessRows = group.contains { rows[$0].isSymbolImage }
            }
            for index in group {
                // Symbols always share the widest column, even when imageless rows stay unindented.
                let width = rows[index].image == nil && !indentsImagelessRows ? 0 : symbolColumnWidth
                iconWidths[index] = rows[index].iconWidth(symbolColumnWidth: width, bitmapColumnWidth: imageColumnWidth)
            }
            start = end + 1
        }
        // Width measurement reserves the shared column even for unindented groups and headers.
        let contentWidth =
            (rows.lazy.filter { $0.rowHeight > 0 }.map { row in
                let iconWidth: CGFloat
                if #available(macOS 26, *), row.image == nil {
                    iconWidth = measuredSymbolColumnWidth
                } else {
                    iconWidth = row.iconWidth(symbolColumnWidth: symbolColumnWidth, bitmapColumnWidth: imageColumnWidth)
                }
                return row.titleWidthWithInsets + (iconWidth > 0 ? iconWidth + AlternativeMenuStyle.current.iconSpacing : 0)
            }.max() ?? 0) + trailingColumnWidth

        self.rows = rows
        self.keyColumnWidth = keyColumnWidth
        self.modifierColumnWidth = modifierColumnWidth
        self.trailingColumnWidth = trailingColumnWidth
        self.iconWidths = iconWidths
        self.contentWidth = contentWidth
    }

    /// Row ranges are consecutive. Search the upper edges so a shared
    /// boundary skips any number of zero-height separators.
    func rowIndex(atOffset offset: CGFloat, before bottom: CGFloat = .infinity) -> Int? {
        let rows = self.rows
        var lower = rows.startIndex
        var upper = rows.endIndex
        while lower < upper {
            let middle = (lower + upper) / 2
            if rows[middle].verticalRange.upperBound <= offset {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        guard lower < rows.endIndex, rows[lower].verticalRange.lowerBound < bottom, rows[lower].verticalRange.contains(offset) else {
            return nil
        }
        return lower
    }

    /// When Up scans back through disabled rows, NSMenu checks where the
    /// last item would fit at the first page's lower scroll arrow.
    func clearsLastRowOnUp(viewportHeight: CGFloat, growth: CGFloat, countsArrow: Bool) -> Bool {
        let style = AlternativeMenuStyle.current
        guard let last = rows.last, last.verticalRange.lowerBound >= viewportHeight else { return false }
        if countsArrow, growth >= last.rowHeight + style.padding { return false }
        let edge = viewportHeight - style.minimumRowHeight
        guard let index = rowIndex(atOffset: edge) else { return false }
        // The row must start on the opening page and end inside the arrow.
        let visible = edge - rows[index].verticalRange.lowerBound
        let clipped = last.rowHeight - visible
        return visible <= growth || clipped <= 0 || clipped >= style.minimumRowHeight
    }

    func checkSubmenuAnchor(afterGrowingFrom top: CGFloat, fromEnd: Bool, bottom: CGFloat) {
        guard let selection, rows[selection].hasSubmenu, let window = scrollView?.window else { return }
        // During upward growth NSMenu finds the parent in the previous
        // viewport. Walking down beyond a full screen lays out a new page.
        let growth = window.frame.maxY - top
        guard growth > 0, fromEnd || offset == 0 else { return }
        if rows[selection].verticalRange.lowerBound >= bottom - growth {
            unanchoredRow = selection
        }
    }

    func nextScrollStep(before index: Int, below bottom: CGFloat) -> Int? {
        guard index > 0, rows[index].verticalRange.lowerBound > bottom else { return nil }
        let style = AlternativeMenuStyle.current
        // When the window grows downward, each step can reveal another
        // disabled row. Recheck the edge until the screen is full.
        if let window = scrollView?.window, let screen = window.screen,
            window.frame.minY > screen.visibleFrame.minY + style.screenEdgeInset {
            return rowIndex(atOffset: bottom)
        }
        // The last disabled row can remove the down arrow and expose the
        // target in its place. The intervening rows can be skipped together.
        let remaining = contentHeight - style.padding - rows[index].verticalRange.lowerBound
        return remaining <= 2 * style.minimumRowHeight + style.padding ? index - 1 : nil
    }

    /// NSMenu tracks only rows that reached the viewport before the window grew.
    /// A partial last tick briefly scrolls the excess before resizing the list.
    func rowAfterGrowing(at position: CGFloat, from oldHeight: CGFloat, by growth: CGFloat, firstTick: Bool) -> Int? {
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let excess = line - growth
        let shift = excess > style.padding ? excess : 0
        let bottom = oldHeight - line + shift
        if let row = rowIndex(atOffset: position, before: bottom) {
            return row
        }
        // Later ticks can retain a highlight from the brief appearance of the
        // up arrow. The first pointer event clears that intermediate highlight.
        if !firstTick, shift > 0 {
            let keepsDownArrow = growth - shift > 2 * style.padding
            let interim = position - line + (keepsDownArrow ? shift : 0)
            return rowIndex(atOffset: interim, before: bottom) ?? selection
        }
        return selection
    }

    func scrollAvailability(viewportHeight: CGFloat, topPadding: CGFloat) -> AlternativeMenuScrollAvailability {
        AlternativeMenuScrollAvailability(
            offset: offset,
            contentHeight: contentHeight,
            viewportHeight: viewportHeight,
            topPadding: topPadding,
            upArrowOverride: upArrowOverride,
            downArrowThreshold: downArrowThreshold
        )
    }
}

extension AlternativeMenuViewState {
    func growthDistance(by delta: CGFloat, clamped: CGFloat, maximum: CGFloat, fromWheel: Bool) -> CGFloat {
        guard delta > 0 else { return clamped }
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        // A deferred down arrow still occupies a full line. End reveals
        // the entire footer. A single tick can also include both insets.
        if downArrowThreshold == -line {
            let remaining = maximum - offset
            let footer = min(maximum, remaining + line)
            if remaining <= 2 * style.padding { return footer }
            if !fromWheel { return min(delta, footer) }
        }
        // A wheel tick can grow the panel by more than the remaining
        // scroll distance, but never past the content height.
        return fromWheel ? min(delta, maximum) : clamped
    }

    /// NSMenu counts the up arrow once when growing and scrolling together.
    /// The next scroll consumes that line, even if initiated by the keyboard.
    func wheelOffset(
        _ proposed: CGFloat, from start: CGFloat, requested: CGFloat, maximum: CGFloat, growth: (above: CGFloat, below: CGFloat)
    ) -> CGFloat {
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let padding = style.padding
        let adjustment = wheelArrowAdjustment
        wheelArrowAdjustment = 0
        let addsArrow = growth.above >= line + padding
        let multipleLines = requested - start > line && adjustment == 0 && !addsArrow
        let previousMaximum = maximum + growth.above + growth.below
        // A multi-line event leaves the down arrow in place until the next
        // tick, even when that tick only removes the arrow without scrolling.
        let keepsDownArrow = multipleLines && maximum > 0 && (previousMaximum - start > 2 * padding || previousMaximum > maximum)
        defer {
            downArrowThreshold = keepsDownArrow || wheelArrowAdjustment > 0 ? -line : nil
        }
        if multipleLines {
            if previousMaximum > maximum, maximum > 0 {
                if previousMaximum <= 2 * padding { return 0 }
                // If the menu reaches the footer before the final line,
                // leave that line for the up arrow after growth.
                let beforeLastLine = requested - line
                if previousMaximum <= beforeLastLine + 2 * padding || maximum + padding <= beforeLastLine {
                    wheelArrowAdjustment = line
                }
            }
            return min(proposed, maximum)
        }

        // When the arrow returns at the top, NSMenu checks for the footer
        // against the old bottom edge, then clamps to the expanded viewport.
        let returningFromTop = adjustment > 0 && start == 0
        let remaining = maximum - proposed + (returningFromTop ? growth.below : 0)
        let reachesEnd = requested > start && remaining <= 2 * padding
        if reachesEnd, maximum <= (returningFromTop ? requested : line) - padding {
            // A correction beyond the top padding would clip the first row.
            // Keep the arrow pending while the footer is in view instead.
            if maximum > 0, adjustment > 0 || addsArrow { wheelArrowAdjustment = line }
            return maximum
        }
        let position = proposed - adjustment
        // NSMenu counts each extra line of an upward tick toward reaching the top.
        let topTolerance = padding + max(0, start - requested - line)
        if !reachesEnd, position <= topTolerance {
            if requested < start, maximum > padding, requested - adjustment + line > 2 * padding {
                wheelArrowAdjustment = line
            }
            return 0
        }
        if addsArrow { wheelArrowAdjustment = line }
        if reachesEnd {
            return adjustment > 0 ? min(proposed, maximum) - adjustment : maximum
        }
        return position + wheelArrowAdjustment
    }
}
