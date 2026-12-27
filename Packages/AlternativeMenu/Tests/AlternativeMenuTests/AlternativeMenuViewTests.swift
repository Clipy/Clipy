//
//  AlternativeMenuViewTests.swift
//  AlternativeMenu
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import SwiftUI
import Testing

@testable import AlternativeMenu

@MainActor
struct AlternativeMenuViewTests {
    @Test
    func keepsWidthWithoutKeyEquivalents() {
        let view = AlternativeMenuView(header: nil)
        let item = AlternativeMenuItem.action("Clipboard history item") { _ in }
        let row = AlternativeMenuRowData(item: item, verticalOffset: 0)

        view.setRows([item], selectedIndex: nil)
        #expect(view.preferredWidth == row.titleWidthWithInsets + AlternativeMenuStyle.current.padding * 2)
    }

    @Test(arguments: [
        ("-A", [Int]()),
        ("A-", []),
        ("--A--", []),
        ("A--B", [1]),
        ("---", []),
        ("-H-D--B-", [2, 4])
    ])
    func collapsesSeparatorsWithoutChangingRowIndexes(_ sample: (pattern: String, visibleSeparators: [Int])) throws {
        let items: [AlternativeMenuItem] = sample.pattern.map { character in
            switch character {
            case "-": .separator
            case "H": .sectionHeader("Header")
            case "D": .action("Disabled", isEnabled: false) { _ in }
            default: .action(String(character)) { _ in }
            }
        }
        let view = AlternativeMenuView(header: nil)
        let selectedIndex = items.lastIndex(where: \.isEnabled)
        view.setRows(items, selectedIndex: selectedIndex)
        view.frame = NSRect(x: 0, y: 0, width: 300, height: view.preferredHeight)
        let state = try #require(Mirror(reflecting: view).descendant("state") as? AlternativeMenuViewState)
        try #require(state.rows.count == items.count)

        var accumulatedHeight: CGFloat = 0
        for (index, item) in items.enumerated() {
            let expectedHeight: CGFloat = item.isSeparator
                ? (sample.visibleSeparators.contains(index) ? AlternativeMenuStyle.current.separatorRowHeight : 0)
                : AlternativeMenuStyle.current.minimumRowHeight
            #expect(state.rows[index].verticalRange == accumulatedHeight..<(accumulatedHeight + expectedHeight))
            if expectedHeight > 0 {
                let point = view.convert(NSPoint(x: 150, y: view.viewportTopInset + accumulatedHeight + expectedHeight / 2), to: nil)
                #expect(view.rowIndex(at: point) == index)
            }
            accumulatedHeight += expectedHeight
        }
        #expect(view.preferredHeight == accumulatedHeight + AlternativeMenuStyle.current.padding * 2)
        let accessibilityRows = try #require(view.menuAccessibilityView.accessibilityChildren() as? [NSAccessibilityElement])
        #expect(accessibilityRows.map { $0.accessibilityTitle() } == items.filter { !$0.isSeparator }.map(\.title))
        if let selectedIndex {
            let selected = try #require(view.menuAccessibilityView.accessibilitySelectedChildren()?.first as? NSAccessibilityElement)
            #expect(selected.accessibilityTitle() == items[selectedIndex].title)
        }
    }

    @Test
    func locatesRowEdgesAcrossCollapsedSeparatorsAndDifferentHeights() throws {
        let view = AlternativeMenuView(header: nil)
        let image = NSImage(size: NSSize(width: 24, height: 77))
        let state = try #require(Mirror(reflecting: view).descendant("state") as? AlternativeMenuViewState)
        #expect(state.rowIndex(atOffset: 0) == nil)
        view.setRows([
            .separator, .separator, .sectionHeader("Group"),
            .action("Preview", image: image) { _ in },
            .separator, .separator, .separator,
            .action("Next") { _ in }, .separator
        ], selectedIndex: nil)

        #expect(state.rowIndex(atOffset: -0.25) == nil)
        for index in [2, 3, 4, 7] {
            let range = state.rows[index].verticalRange
            #expect(state.rowIndex(atOffset: range.lowerBound) == index)
            #expect(state.rowIndex(atOffset: range.upperBound.nextDown) == index)
        }
        #expect(state.rowIndex(atOffset: state.rows[7].verticalRange.upperBound) == nil)
        #expect(state.rowIndex(atOffset: state.contentHeight) == nil)
    }

    @Test
    func treatsOnlySeparatorsAsEmptyHeaderContents() {
        let header = AlternativeMenuHeader(height: 30, minimumWidth: 0) { EmptyView() }
        let view = AlternativeMenuView(header: header)
        view.setRows([], selectedIndex: nil)
        let emptySize = NSSize(width: view.preferredWidth, height: view.preferredHeight)

        view.setRows([.separator, .separator], selectedIndex: nil)

        #expect(NSSize(width: view.preferredWidth, height: view.preferredHeight) == emptySize)
        #expect(view.menuAccessibilityView.accessibilityChildren()?.isEmpty == true)
    }

    @Test(arguments: [false, true])
    func reservesOneHeaderHeightRegardlessOfViewCount(empty: Bool) throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let header = empty
            ? AlternativeMenuHeader(height: 40, minimumWidth: 220) { EmptyView() }
            : AlternativeMenuHeader(height: 40, minimumWidth: 220) {
                Text("Title")
                Text("Subtitle")
            }
        let panel = AlternativeMenuPanel(header: header)
        defer { panel.dismiss() }
        panel.setItems([.action("First") { _ in }, .action("Last") { _ in }], highlightsFirstItem: false)
        panel.open(at: NSPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY))

        let view = panel.menuView
        let rows = view.menuAccessibilityView
        let viewport = view.convert(rows.bounds, from: rows)
        #expect(viewport.minY == header.height)
        #expect(viewport.maxY == view.bounds.maxY)
        #expect(viewport.width == view.bounds.width)
        let point = view.convert(NSPoint(x: viewport.midX, y: viewport.minY + 1), to: nil)
        #expect(!view.isInHeader(at: point))
        #expect(view.rowIndex(at: point) == 0)
    }

    @Test
    func sharesSelectionEmphasisAndResetsItWhenRowsAreReplaced() throws {
        let view = AlternativeMenuView(header: nil)
        let items: [AlternativeMenuItem] = [
            .submenu("Parent", menu: AlternativeMenu(items: [.action("Child") { _ in }])),
            .action("Other") { _ in }
        ]
        let state = try #require(Mirror(reflecting: view).descendant("state") as? AlternativeMenuViewState)
        view.setRows(items, selectedIndex: 0)
        #expect(state.isSelectionEmphasized)

        view.setExpandedRow(0)
        view.isSelectionEmphasized = false
        #expect(state.highlightedRowIndex == 0)
        #expect(!state.isSelectionEmphasized)

        view.setExpandedRow(nil)
        view.isSelectionEmphasized = true
        #expect(state.isSelectionEmphasized)

        view.setExpandedRow(0)
        view.isSelectionEmphasized = false
        view.setRows(items, selectedIndex: 0)
        #expect(view.expandedRow == nil)
        #expect(state.isSelectionEmphasized)
    }

    @Test
    func pagesThroughATallRowInBothDirections() throws {
        let fixture = try ScrollFixture(items: [tallItem, .action("Next") { _ in }])

        #expect(fixture.view.scrollPage(down: true) == 0)
        let firstPage = fixture.offset
        #expect(firstPage == fixture.maximumOffset)

        #expect(fixture.view.scrollPage(down: true) == 1)
        #expect(fixture.offset == fixture.maximumOffset)

        #expect(fixture.view.scrollPage(down: false) == 0)
        #expect(fixture.offset == 0)
        #expect(fixture.view.scrollPage(down: false) == 0)
        #expect(fixture.offset == firstPage)
    }

    @Test
    func homeAndEndCanRevealOppositeEdgesOfATallRow() throws {
        let fixture = try ScrollFixture(items: [tallItem])

        fixture.view.scrollRowToVisible(0)
        #expect(fixture.offset > 0)
        #expect(fixture.maximumOffset - fixture.offset <= AlternativeMenuStyle.current.padding)

        fixture.view.scrollRowToVisible(0)
        #expect(fixture.offset == 0)
    }

    @Test(arguments: [CGFloat(0), 2])
    func ignoresFooterOnlyOverflowButScrollsWhenActualRowsExtendPastTheViewport(_ rowOverflow: CGFloat) throws {
        let imageHeight = 500 + rowOverflow - AlternativeMenuStyle.current.rowContentVerticalPadding
        let item = AlternativeMenuItem.action("Item", image: NSImage(size: NSSize(width: 16, height: imageHeight))) { _ in }
        let fixture = try ScrollFixture(items: [item])

        #expect(fixture.view.scrollMenuItems(by: 10) == (rowOverflow > 0))
        #expect(fixture.offset == (rowOverflow > 0 ? rowOverflow + AlternativeMenuStyle.current.padding : 0))
    }

    @Test(arguments: [CGFloat(1), 3, 5, 6])
    func wheelRevealsTheFooterAndRestoresTheDownArrow(clipped: CGFloat) throws {
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: 10)
        let fixture = try ScrollFixture(items: items, viewportHeight: line * 10 + style.padding - clipped)
        let view = fixture.view
        let top = view.convert(NSPoint(x: 150, y: line / 2), to: nil)
        let bottom = view.convert(NSPoint(x: 150, y: view.bounds.height - line / 2), to: nil)
        #expect(view.edgeScrollDirection(at: bottom) == 0)

        #expect(view.scrollWheel(by: line))
        #expect(fixture.offset == clipped)
        #expect(view.edgeScrollDirection(at: top) == -1)
        #expect(view.scrollWheel(by: -line))
        #expect(fixture.offset == 0)
        #expect(view.edgeScrollDirection(at: bottom) == 1)
        #expect(view.rowIndex(at: bottom) == nil)

        // Once the arrow is visible, keyboard navigation can reveal the footer too.
        #expect(view.scrollRowToVisible(9))
        #expect(fixture.offset == clipped)
        #expect(view.scrollRowToVisible(0))
        #expect(view.edgeScrollDirection(at: bottom) == 0)
    }

    @Test(arguments: [false, true])
    func revealingARowOnlyAddsTheFooterWhenTheMoveReachesTheRemainingHeight(atBoundary: Bool) throws {
        let style = AlternativeMenuStyle.current
        let height = style.minimumRowHeight
        let items = Array(repeating: AlternativeMenuItem.action("Item") { _ in }, count: 10)
        let fixture = try ScrollFixture(items: items, viewportHeight: height * 5 + (atBoundary ? 0 : 1))

        // Showing row 6 above the down arrow requires three lines of
        // movement at the boundary, with three more lines after that row.
        fixture.view.scrollRowToVisible(6)
        let expected = height * 3 + (atBoundary ? style.padding : -1)
        #expect(fixture.offset == expected)
    }

    @Test
    func retainsPageTargetsForStandardRows() throws {
        let items: [AlternativeMenuItem] = (0..<80).map { index in .action("Row \(index)") { _ in } }
        let fixture = try ScrollFixture(items: items)

        let expectedTargets: [Int]
        if #available(macOS 26, *) {
            expectedTargets = [38, 57, 20, 1]
        } else {
            expectedTargets = [42, 62, 22, 2]
        }
        for (down, expected) in zip([true, true, false, false], expectedTargets) {
            #expect(fixture.view.scrollPage(down: down) == expected)
        }
    }

    @Test(arguments: [false, true])
    func includesInitialTopPaddingWhenPagingAcrossARowBoundary(previousItemIsEnabled: Bool) throws {
        let items = (0..<120).map { index in
            AlternativeMenuItem.action("Row \(index)", isEnabled: previousItemIsEnabled || index != 84) { _ in }
        }
        let fixture = try ScrollFixture(
            items: items,
            viewportHeight: AlternativeMenuStyle.current.minimumRowHeight * 44 - 2
        )

        #expect(fixture.view.scrollPage(down: true) == 85)
    }

    @Test(arguments: [false, true], [CGFloat(0), 1, 21])
    func downArrowHoverUsesOnlyTheBottomTwentyPoints(hasHeader: Bool, extra: CGFloat) throws {
        let header = hasHeader ? AlternativeMenuHeader(height: 36, minimumWidth: 240) { EmptyView() } : nil
        let line = AlternativeMenuStyle.current.minimumRowHeight
        let rows = Array(repeating: AlternativeMenuItem.action("Item") { _ in }, count: 12)
        let fixture = try ScrollFixture(items: rows, header: header, viewportHeight: 6 * line + extra)
        let view = fixture.view
        for distance in [CGFloat(19), 20, 21, line] {
            let point = view.convert(NSPoint(x: 150, y: view.bounds.height - distance), to: nil)
            #expect(view.edgeScrollDirection(at: point) == (distance <= 20 ? 1 : 0))
            // Only the portion of a row extending above the indicator makes it hittable.
            let index: Int? = distance > 20 && distance > extra && extra > 0 ? 5 : nil
            #expect(view.rowIndex(at: point) == index)
        }
    }

    @Test(arguments: [false, true])
    func upArrowHoverStartsAtTheTopOfTheListAndUsesOnlyTwentyPoints(hasHeader: Bool) throws {
        let header = hasHeader ? AlternativeMenuHeader(height: 40, minimumWidth: 240) { EmptyView() } : nil
        let items: [AlternativeMenuItem] = (0..<80).map { index in .action("Row \(index)") { _ in } }
        let fixture = try ScrollFixture(items: items, header: header)
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        // Position the boundary between rows 4 and 5 one point inside the indicator.
        let offset = 4 * line + (hasHeader ? 0 : style.padding) + 1
        try #require(fixture.view.scrollMenuItems(by: offset))

        let top = header?.height ?? 0
        for distance in [CGFloat(1), 19, 20, 21, line - 1, line - 0.5, line] {
            let point = fixture.view.convert(NSPoint(x: 150, y: top + distance), to: nil)
            #expect(fixture.view.edgeScrollDirection(at: point) == (distance <= 20 ? -1 : 0))
            let row = distance < line - 1 ? 4 : 5
            #expect(fixture.view.rowIndex(at: point) == (distance <= 20 ? nil : row))
        }
        if hasHeader {
            let headerPoint = fixture.view.convert(NSPoint(x: 150, y: top - 1), to: nil)
            #expect(fixture.view.edgeScrollDirection(at: headerPoint) == 0)
            #expect(fixture.view.rowIndex(at: headerPoint) == nil)
        }
    }

    private var tallItem: AlternativeMenuItem {
        .action("Tall", image: NSImage(size: NSSize(width: 16, height: 1_200))) { _ in }
    }

    @MainActor
    private struct ScrollFixture {
        let view: AlternativeMenuView
        private let scroll: NSScrollView

        var offset: CGFloat { scroll.documentVisibleRect.minY }
        var maximumOffset: CGFloat { view.preferredHeight - view.bounds.height }

        init(items: [AlternativeMenuItem], header: AlternativeMenuHeader? = nil, viewportHeight: CGFloat = 500) throws {
            let viewport = NSRect(x: 0, y: 0, width: 300, height: viewportHeight)
            self.view = AlternativeMenuView(header: header)
            view.frame = NSRect(origin: .zero, size: NSSize(width: viewport.width, height: viewport.height + view.viewportTopInset))
            view.setRows(items, selectedIndex: nil)

            self.scroll = NSScrollView(frame: viewport)
            var documentFrame = viewport
            documentFrame.size.height = view.preferredHeight - view.viewportTopInset
            scroll.documentView = FlippedDocument(frame: documentFrame)
            let state = try #require(Mirror(reflecting: view).descendant("state") as? AlternativeMenuViewState)
            state.scrollView = scroll
        }
    }

    private final class FlippedDocument: NSView {
        override var isFlipped: Bool { true }
    }
}
