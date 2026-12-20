// swiftlint:disable file_length

//
//  AlternativeMenuPanelTests.swift
//  AlternativeMenu
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import SwiftUI
import Testing

@testable import AlternativeMenu

@MainActor
struct AlternativeMenuPanelTests { // swiftlint:disable:this type_body_length
    @Test(arguments: [false, true])
    func keepsMenuPanelsAboveTheMenuBarAcrossSpaces(acceptsKeyboard: Bool) {
        _ = NSApplication.shared
        let panel = AlternativeMenuPanel(acceptsKeyboard: acceptsKeyboard)

        #expect(panel.level == .popUpMenu)
        #expect(panel.collectionBehavior.contains([.canJoinAllSpaces, .stationary]))
    }

    @Test
    func capsUpdatedWidthToItsScreen() throws {
        let panel = try makePanel(minimumWidth: 100_000)
        defer { panel.dismiss() }
        let screen = try #require(panel.screen)
        let inset = AlternativeMenuStyle.current.screenEdgeInset
        let limit = min(screen.frame.width * 0.6, screen.frame.width - inset * 2)

        panel.updateItems([.action("Item") { _ in }], highlightsFirstItem: false)

        #expect((floor(limit)...ceil(limit)).contains(panel.frame.width))
        #expect(panel.frame.minX >= screen.frame.minX + inset)
        #expect(panel.frame.maxX <= screen.frame.maxX - inset)
        #expect(panel.frame.minY >= screen.visibleFrame.minY + inset)
        #expect(panel.frame.maxY <= screen.frame.maxY - inset)
    }

    @Test
    func roundsUpdatedWidthUpToFitContent() throws {
        let panel = try makePanel(minimumWidth: 240.5)
        defer { panel.dismiss() }
        _ = try #require(panel.screen)

        panel.updateItems([.action("Item") { _ in }], highlightsFirstItem: false)

        #expect(panel.menuView.preferredWidth == 240.5)
        #expect(panel.frame.width == 241)
    }

    @Test(arguments: [false, true])
    func growsIntoTheMenuBarWithoutEnteringTheDockAndKeepsItsFrameAfterUpdating(hasHeader: Bool) throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let header = hasHeader ? AlternativeMenuHeader(height: 30, minimumWidth: 240) { EmptyView() } : nil
        let panel = AlternativeMenuPanel(header: header)
        defer { panel.dismiss() }
        let initialFrame = NSRect(x: screen.frame.midX, y: screen.frame.midY - 50, width: 240, height: 100)
        panel.setFrame(initialFrame, display: false)
        let items = (0..<500).map { AlternativeMenuItem.action("Item \($0)") { _ in } }
        panel.setItems(items, highlightsFirstItem: false)
        let grow = try #require(panel.menuView.growMenuHeightBy)

        let growth = grow(screen.frame.height)
        let expandedFrame = panel.frame
        let inset = AlternativeMenuStyle.current.screenEdgeInset
        #expect(expandedFrame.minY == screen.visibleFrame.minY + inset)
        #expect(expandedFrame.maxY == screen.frame.maxY - inset)
        #expect(growth == expandedFrame.height - initialFrame.height)
        #expect(grow(screen.frame.height) == 0)
        #expect(panel.constrainFrameRect(expandedFrame, to: screen) == expandedFrame)

        panel.updateItems(items, highlightsFirstItem: false)
        #expect(panel.frame == expandedFrame)
    }

    @Test(arguments: [CGFloat(-1), 0, 1, 4, 5, 6], [false, true])
    func offsetsOnlyAnchorsAtOrBelowTheVisibleScreenBottom(_ offset: CGFloat, hasHeader: Bool) throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let header = hasHeader ? AlternativeMenuHeader(height: 30, minimumWidth: 240) { EmptyView() } : nil
        let panel = AlternativeMenuPanel(header: header)
        defer { panel.dismiss() }
        let inset = AlternativeMenuStyle.current.screenEdgeInset
        let padding = offset <= 0 ? AlternativeMenuStyle.current.padding : 0
        let expectedBottom = screen.visibleFrame.minY + max(offset, inset + padding)
        let items = Array(repeating: AlternativeMenuItem.action("First") { _ in }, count: hasHeader ? 1 : 3)
        panel.setItems(items, highlightsFirstItem: false)

        panel.open(at: NSPoint(x: screen.frame.midX, y: screen.visibleFrame.minY + offset))

        #expect(panel.frame.minY == expectedBottom)
        panel.updateItems(items + [.action("Last") { _ in }], highlightsFirstItem: false)
        #expect(panel.frame.minY == expectedBottom)

        panel.dismiss()
        panel.setItems(items, highlightsFirstItem: false)
        panel.open(at: NSPoint(x: screen.frame.midX, y: screen.visibleFrame.minY + inset))
        #expect(panel.frame.minY == screen.visibleFrame.minY + inset)
    }

    @Test(arguments: [1, 2, 3], [false, true])
    func shortMenusReserveTwoRowsWhenTheFirstCannotFitBelowTheAnchor(count: Int, leadingSeparator: Bool) throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let style = AlternativeMenuStyle.current
        let bottom = screen.visibleFrame.minY + style.screenEdgeInset
        let anchor = NSPoint(x: screen.frame.midX, y: bottom + 8)
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        var items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: count)
        if leadingSeparator {
            items.insert(.separator, at: 0)
        }
        panel.setItems(items, highlightsFirstItem: false)
        panel.open(at: anchor)

        if count == 1 || (count == 2 && !leadingSeparator) {
            let topPadding = leadingSeparator ? 0 : style.padding
            #expect(panel.frame.maxY == bottom + style.minimumRowHeight * 2 + style.padding + topPadding)
        } else {
            #expect(panel.frame.minY == anchor.y)
        }
        #expect(panel.frame.height == panel.menuView.preferredHeight)
    }

    @Test(arguments: [false, true], [false, true])
    func openingDirectionUsesFourTimesTheFirstRowHeight(belowThreshold: Bool, leadingSeparator: Bool) throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let style = AlternativeMenuStyle.current
        let image = NSImage(size: NSSize(width: 32, height: 46))
        let first = AlternativeMenuItem.action("Preview", image: image) { _ in }
        var items = [first] + Array(repeating: .action("Row") { _ in }, count: 10)
        if leadingSeparator {
            items.insert(.separator, at: 0)
        }
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        panel.setItems(items, highlightsFirstItem: false)
        let rowHeight = leadingSeparator ? style.minimumRowHeight : AlternativeMenuRowData(item: first, verticalOffset: 0).rowHeight
        let topPadding = leadingSeparator ? 0 : style.padding
        let boundary = screen.visibleFrame.minY + style.screenEdgeInset + rowHeight * 4 - topPadding
        let anchor = NSPoint(x: screen.frame.midX, y: boundary - (belowThreshold ? 1 : 0))
        panel.open(at: anchor)
        if belowThreshold {
            #expect(panel.frame.minY == anchor.y)
        } else {
            #expect(panel.frame.maxY == anchor.y + topPadding)
        }
    }

    @Test(arguments: [CGFloat(0), 3, 6, 7, 10, 15, 24], [false, true])
    func screenSizedPreviewRetainsBothInsetsNearTheBottom(gap: CGFloat, oversized: Bool) throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let style = AlternativeMenuStyle.current
        let top = screen.frame.maxY - style.screenEdgeInset
        let bottom = screen.visibleFrame.minY + style.screenEdgeInset
        let rowHeight = top - bottom + (oversized ? style.minimumRowHeight : -6)
        let image = NSImage(size: NSSize(width: 28, height: rowHeight - style.rowContentVerticalPadding))
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        panel.setItems([.action("Preview", image: image) { _ in }], highlightsFirstItem: false)
        panel.open(at: NSPoint(x: screen.frame.midX, y: bottom + gap))

        let opensAbove = !oversized && gap <= 6
        let expectedHeight = max(2 * style.padding, opensAbove ? 6 : gap)
        #expect(panel.frame.maxY == (opensAbove ? top : bottom + gap))
        #expect(panel.frame.height == expectedHeight)
        let row = try #require(panel.menuView.rowScreenFrame(0, clippedToViewport: false))
        #expect(row.maxY == panel.frame.minY + max(expectedHeight, style.minimumRowHeight) - style.padding)
        #expect(panel.menuView.rowScreenFrame(0) == nil)
        let point = panel.convertPoint(fromScreen: NSPoint(x: row.midX, y: row.maxY - 1))
        #expect(panel.menuView.accessibilityRowIndex(at: point) == 0)
    }

    @Test
    func growingDownwardRevealsTheRestOfATallFirstItem() throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        let style = AlternativeMenuStyle.current
        let available = screen.frame.maxY - screen.visibleFrame.minY - style.screenEdgeInset * 2
        let rowHeight = floor(available / 2) + style.minimumRowHeight * 4
        let image = NSImage(size: NSSize(width: 20, height: rowHeight - style.rowContentVerticalPadding))
        let first = AlternativeMenuItem.action("Large image", image: image) { _ in }
        let items = [first] + Array(repeating: .action("Row") { _ in }, count: 4)
        panel.setItems(items, highlightsFirstItem: false)
        panel.open(at: NSPoint(x: screen.frame.midX, y: screen.visibleFrame.minY + style.minimumRowHeight * 5))
        let initial = panel.frame
        #expect(initial.maxY == screen.frame.maxY - style.screenEdgeInset)

        panel.moveSelection(by: 1)
        #expect(panel.frame.maxY == initial.maxY)
        #expect(panel.frame.minY < initial.minY)
        #expect(panel.menuView.rowScreenFrame(4)?.height == style.minimumRowHeight)
        let fullFrame = try #require(panel.menuView.rowScreenFrame(0, clippedToViewport: false))
        #expect(fullFrame.maxY > panel.frame.maxY)

        panel.moveSelection(by: 1)
        panel.moveSelection(by: -1)
        #expect(panel.menuView.rowScreenFrame(0)?.height == rowHeight)
    }

    @Test(arguments: [false, true], [CGFloat(0), 1, 3])
    func wheelCanRevealClippedFooterWithoutScrollingRows(opensAbove: Bool, visiblePadding: CGFloat) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        let count = opensAbove ? Int((screen.availableHeight - 2 * style.padding) / line) - 1 : 8
        let items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: count)
        panel.setItems(items, highlightsFirstItem: false)
        let listHeight = CGFloat(count) * line + visiblePadding
        let anchor = opensAbove ? screen.top - style.padding - listHeight : screen.bottom + listHeight
        panel.open(at: NSPoint(x: screen.midX, y: anchor))
        let view = panel.menuView
        #expect(view.rowScreenFrame(count - 1)?.minY == panel.frame.minY + visiblePadding)

        _ = view.scrollPage(down: true)
        #expect(panel.frame.height == style.padding + listHeight)
        #expect(view.scrollWheel(by: line))
        #expect(panel.frame.height == view.preferredHeight)
        #expect(view.rowScreenFrame(0)?.height == line)
        #expect(view.rowScreenFrame(count - 1)?.minY == panel.frame.minY + style.padding)
        #expect(!view.scrollWheel(by: line))
    }

    @Test(arguments: [false, true], [false, true])
    func cancellationCannotChangeTheNextPresentation(duringFade: Bool, blinksSelection: Bool) async throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let point = NSPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY)
        let root = AlternativeMenuPanel()
        let child = AlternativeMenuPanel(acceptsKeyboard: false)
        let panels = [root, child]
        for panel in panels {
            panel.setItems([.action("Previous") { _ in }], highlightsFirstItem: true)
        }
        root.open(at: point)
        child.openSubmenu(beside: root, rowFrame: try #require(root.menuView.rowScreenFrame(0)), prefersLeft: false)
        var completed = false
        let fadeStarted = AsyncStream<Void>.makeStream()
        var finishFade: CheckedContinuation<Void, Never>?
        let task = child.animateDismissal(
            fading: panels,
            blinksSelection: blinksSelection,
            fade: { fadingPanels in
                fadingPanels.forEach { $0.alphaValue = 0.5 }
                await withCheckedContinuation { continuation in
                    finishFade = continuation
                    fadeStarted.continuation.yield()
                }
            },
            completion: { completed = true }
        )
        defer {
            task.cancel()
            finishFade?.resume()
            fadeStarted.continuation.finish()
            panels.forEach { $0.dismiss() }
        }

        if duringFade {
            var starts = fadeStarted.stream.makeAsyncIterator()
            _ = await starts.next()
            #expect(child.alphaValue == 0.5)
            #expect(root.alphaValue == 0.5)
            #expect(!child.menuView.hidesSelection)
            #expect(child.selection == 0)
        }

        task.cancel()
        for panel in panels.reversed() {
            panel.dismiss()
            #expect(!panel.isVisible)
            #expect(panel.alphaValue == 0)
            panel.setItems([.action("Next") { _ in }], highlightsFirstItem: true)
        }
        root.open(at: point)
        child.openSubmenu(beside: root, rowFrame: try #require(root.menuView.rowScreenFrame(0)), prefersLeft: false)
        // Deliver the old animation's completion only after the panels have been reused.
        finishFade?.resume()
        finishFade = nil
        await task.value

        #expect(!completed)
        for panel in panels {
            #expect(panel.isVisible)
            #expect(panel.alphaValue == 1)
            #expect(!panel.menuView.hidesSelection)
            #expect(panel.items.first?.title == "Next")
            #expect(panel.selection == 0)
        }
    }

    @Test
    func fractionalWheelTicksMoveWholeLinesInBothDirections() throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let count = screen.rowsPerScreen + 10
        let panel = screen.openPanel(Array(repeating: .action("Row") { _ in }, count: count))
        defer { panel.dismiss() }

        let wheel = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 0, wheel2: 0, wheel3: 0))
        for (ticks, lines) in [(-0.25, 1), (-1.25, 2), (-2.0, 2), (0, 0), (0.25, -1), (1.25, -2)] {
            let before = try #require(panel.menuView.rowScreenFrame(0, clippedToViewport: false))
            wheel.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: ticks)
            let event = try #require(NSEvent(cgEvent: wheel))
            #expect(panel.scrollWheelByEvent(event) == (lines != 0))
            let after = try #require(panel.menuView.rowScreenFrame(0, clippedToViewport: false))
            #expect(after.minY - before.minY == CGFloat(lines) * style.minimumRowHeight)
        }
    }

    @Test(arguments: [false, true])
    func reversingAtTheTopLimitsDownwardGrowthToTheScrollIndicator(fromWheel: Bool) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        // Open above the anchor with 2½ lines of content still hidden.
        let anchor = screen.bottom + 4 * line - style.padding - 1
        let height = screen.top - anchor + 2.5 * line
        let items = makeItems(menuHeight: height, imageWidth: 20)
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        panel.setItems(items, highlightsFirstItem: false)
        panel.open(at: NSPoint(x: screen.midX, y: anchor))
        let view = panel.menuView
        try #require(view.scrollWheel(by: line))
        try #require(panel.frame.minY == anchor - line)

        if fromWheel {
            #expect(view.scrollWheel(by: -7 * line))
        } else {
            #expect(view.scrollPage(down: false) == 0)
        }

        // Page Up counts the top padding as part of the arrow. The wheel uses a full line.
        let expectedBottom = anchor - 3 * line + (fromWheel ? 0 : style.padding)
        #expect(panel.frame.minY == expectedBottom)
        #expect(panel.frame.height == height)
        #expect(view.rowScreenFrame(0)?.maxY == expectedBottom + height - style.padding)
    }

    @Test(arguments: [CGFloat?.none, 1, 5, 6, 10, 11, 12])
    func wheelReversalHidesTheUpArrowOnceAllRowsFit(remaining: CGFloat?) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let height = screen.availableHeight - 2 * line + (remaining ?? 2 * line)
        let items = makeItems(menuHeight: height, imageWidth: 20)
        let panel = screen.openPanel(items, bottomGap: 3 * line)
        defer { panel.dismiss() }
        let view = panel.menuView
        try #require(view.scrollWheel(by: line))
        try #require(view.scrollWheel(by: -line))
        let fitsOnReversal = remaining != nil
        try #require((panel.frame.height == view.preferredHeight) == fitsOnReversal)
        if let remaining {
            let shift = remaining <= 2 * style.padding ? line : line - remaining
            #expect(panel.frame.maxY == screen.top - shift)
        }
        #expect(view.scrollWheel(by: line) == !fitsOnReversal)
        #expect(panel.frame.height == view.preferredHeight)
        let first = NSPoint(x: panel.frame.midX, y: panel.frame.maxY - line / 2)
        #expect(panel.edgeScrollDirection(at: first) == 0)
        #expect(panel.rowIndex(at: first) == 0)
        #expect(view.rowScreenFrame(0)?.height == line)
    }

    @Test(arguments: [1, 2, 3], [CGFloat(11), 15, 18, 20])
    func downwardWheelTicksFinishGrowingEvenWhenLessThanALineRemains(ticks: Int, remaining: CGFloat) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let overflow = CGFloat(ticks - 2) * line + remaining
        let items = makeItems(menuHeight: screen.availableHeight + overflow, imageWidth: 20)
        let panel = screen.openPanel(items, bottomGap: CGFloat(ticks) * line)
        defer { panel.dismiss() }
        let view = panel.menuView
        for _ in 1..<ticks { try #require(view.scrollWheel(by: line)) }
        let last = items.count - 1
        let before = try #require(view.rowScreenFrame(last, clippedToViewport: false))
        try #require(panel.frame.minY == screen.bottom + line)
        try #require(before.minY == panel.frame.minY + style.padding - remaining)
        #expect(view.scrollWheel(by: line))
        let bottom = screen.bottom - min(0, overflow)
        #expect(panel.frame.maxY == screen.top)
        #expect(panel.frame.minY == bottom)
        #expect(view.rowScreenFrame(last)?.minY == bottom + style.padding)
        #expect(panel.edgeScrollDirection(at: NSPoint(x: screen.midX, y: bottom + line / 2)) == 0)
        #expect(!view.scrollWheel(by: line))
    }

    @Test(arguments: [CGFloat(1), 5, 6, 10, 11, 20, 25, 34, 35])
    func reversingTheWheelUsesTheSpaceBelowTheMenuBeforeSnappingToTheFooter(overflow: CGFloat) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let items = makeItems(menuHeight: screen.availableHeight + overflow, imageWidth: 20)
        let panel = screen.openPanel(items, bottomGap: 3 * line)
        defer { panel.dismiss() }
        let view = panel.menuView
        let top = NSPoint(x: screen.midX, y: screen.top - line / 2)
        let bottom = NSPoint(x: screen.midX, y: screen.bottom + line / 2)
        try #require(view.scrollWheel(by: line))
        try #require(view.scrollWheel(by: -line))
        try #require(panel.frame.minY == screen.bottom + line)
        #expect(view.scrollWheel(by: line))
        #expect(panel.frame.minY == screen.bottom)
        let first = try #require(view.rowScreenFrame(0, clippedToViewport: false))
        // At most two insets can snap to the footer before growth. Otherwise
        // the returning arrow occupies the first line without moving the rows.
        let snaps = overflow <= 2 * style.padding
        #expect(first.maxY == screen.top - style.padding + (snaps ? overflow : 0))
        #expect(panel.edgeScrollDirection(at: top) == (snaps ? 0 : -1))
        #expect(panel.edgeScrollDirection(at: bottom) == 1)
        #expect(view.scrollWheel(by: -line))
        #expect(panel.edgeScrollDirection(at: top) == 0)
        #expect(panel.edgeScrollDirection(at: bottom) == (overflow > style.padding ? 1 : 0))
        #expect(view.scrollWheel(by: line))
        #expect(panel.edgeScrollDirection(at: top) == -1)
        #expect(panel.edgeScrollDirection(at: bottom) == (overflow > line + 2 * style.padding ? 1 : 0))
    }

    @Test(arguments: [2, 3], [CGFloat(-5), 0, 1, 10, 11])
    func multiLineWheelTicksLeaveTheFooterForTheNextTick(lines: Int, extra: CGFloat) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let distance = CGFloat(lines) * line
        let items = makeItems(menuHeight: screen.availableHeight + distance + extra, imageWidth: 20)
        let panel = screen.openPanel(items)
        defer { panel.dismiss() }
        let view = panel.menuView
        let bottom = NSPoint(x: screen.midX, y: screen.bottom + line / 2)
        let last = items.count - 1
        #expect(view.scrollWheel(by: distance))
        let row = try #require(view.rowScreenFrame(last, clippedToViewport: false))
        #expect(row.minY == screen.bottom + style.padding - max(0, extra))
        #expect(panel.edgeScrollDirection(at: bottom) == 1)
        #expect(panel.rowIndex(at: bottom) == nil)
        // The next tick can remove the arrow without moving the rows.
        #expect(view.scrollWheel(by: line))
        #expect(view.rowScreenFrame(last)?.minY == screen.bottom + style.padding)
        #expect(panel.edgeScrollDirection(at: bottom) == 0)
        #expect(panel.rowIndex(at: bottom) == last)
        #expect(!view.scrollWheel(by: line))
    }

    @Test(arguments: [1, 2, 3, 4], [false, true])
    func upwardWheelTicksSnapToTheTopWithinOneTickOfTheFirstRow(lines: Int, snaps: Bool) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let distance = CGFloat(lines) * line
        let remaining = distance - line + style.padding + (snaps ? 0 : 1)
        let items = makeItems(menuHeight: screen.availableHeight + distance + remaining, imageWidth: 20)
        let panel = screen.openPanel(items)
        defer { panel.dismiss() }
        let view = panel.menuView
        let top = NSPoint(x: screen.midX, y: screen.top - line / 2)
        try #require(view.scrollWheel(by: 10 * line))
        try #require(view.scrollWheel(by: line))
        #expect(view.scrollWheel(by: -distance))
        let first = try #require(view.rowScreenFrame(0, clippedToViewport: false))
        #expect(first.maxY == screen.top - style.padding + (snaps ? 0 : remaining))
        #expect(panel.edgeScrollDirection(at: top) == (snaps ? 0 : -1))
        #expect(view.scrollWheel(by: line))
        #expect(panel.edgeScrollDirection(at: top) == -1)
        let after = try #require(view.rowScreenFrame(0, clippedToViewport: false))
        #expect(after.maxY == first.maxY + (snaps ? 0 : line))
    }

    @Test(arguments: [CGFloat(-5), -4])
    func multiLineWheelTicksAccountForTheReturningArrowAfterGrowingDown(extra: CGFloat) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let items = makeItems(menuHeight: screen.availableHeight + 2 * line + extra, imageWidth: 20)
        let panel = screen.openPanel(items, bottomGap: 3 * line)
        defer { panel.dismiss() }
        let view = panel.menuView
        let top = NSPoint(x: screen.midX, y: screen.top - line / 2)
        let bottom = NSPoint(x: screen.midX, y: screen.bottom + line / 2)
        #expect(view.scrollWheel(by: 3 * line))
        #expect(panel.frame.minY == screen.bottom)
        #expect(panel.edgeScrollDirection(at: top) == (extra == -style.padding ? 0 : -1))
        #expect(panel.edgeScrollDirection(at: bottom) == 1)
        #expect(view.scrollWheel(by: line))
        let last = try #require(view.rowScreenFrame(items.count - 1, clippedToViewport: false))
        #expect(last.minY == screen.bottom + style.padding - (extra == -style.padding ? line : 0))
        #expect(panel.edgeScrollDirection(at: top) == -1)
        #expect(panel.edgeScrollDirection(at: bottom) == (extra == -style.padding ? 1 : 0))
    }

    @Test
    func aWheelTickCanRevealTheUpArrowWithoutMovingRowsAfterGrowth() throws {
        let screen = try MenuTestScreen()
        let line = AlternativeMenuStyle.current.minimumRowHeight
        let count = screen.rowsPerScreen * 2
        let panel = screen.openPanel(Array(repeating: .action("Row") { _ in }, count: count), gap: 2 * line)
        defer { panel.dismiss() }
        let view = panel.menuView
        try #require(view.scrollWheel(by: 3 * line))
        try #require(panel.frame.maxY == screen.top)
        let point = NSPoint(x: panel.frame.midX, y: screen.top - line / 2)
        let row = try #require(view.rowScreenFrame(4))
        #expect(panel.edgeScrollDirection(at: point) == 0)
        #expect(panel.rowIndex(at: point) == 2)
        #expect(view.scrollWheel(by: line))
        #expect(view.rowScreenFrame(4) == row)
        #expect(panel.edgeScrollDirection(at: point) == -1)
        #expect(panel.rowIndex(at: point) == nil)
    }

    @Test
    func downArrowMatchesHitTestingAtANegativeScrollOffset() throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        // The separator starts half a row above the bottom of the viewport.
        var items = makeItems(menuHeight: screen.availableHeight + style.padding - line / 2, imageWidth: 16)
        let target = items.count - 1
        items.append(.separator)
        items.append(.action("Last") { _ in })
        let panel = screen.openPanel(items)
        defer { panel.dismiss() }
        let view = panel.menuView
        let state = try #require(Mirror(reflecting: view).descendant("state") as? AlternativeMenuViewState)
        try #require(view.scrollWheel(by: line))
        view.layoutSubtreeIfNeeded()
        try #require(view.scrollWheel(by: -line))
        view.layoutSubtreeIfNeeded()
        panel.selectRow(target - 1)
        panel.moveSelection(by: 1)
        try #require(state.offset == -line / 2)

        view.layoutSubtreeIfNeeded()
        try #require(state.scrollAvailability.canScrollUp)
        let bottom = NSPoint(x: panel.frame.midX, y: panel.frame.minY + line / 2)
        #expect(panel.edgeScrollDirection(at: bottom) == 1)
        #expect(panel.rowIndex(at: bottom) == nil)
        #expect(state.scrollAvailability.canScrollDown)
    }

    @Test(arguments: [CGFloat(1), 2, 4])
    func reversingTheWheelRestoresRowsShiftedIntoTheTopPadding(shift: CGFloat) throws {
        let screen = try MenuTestScreen()
        let line = AlternativeMenuStyle.current.minimumRowHeight
        let items = makeItems(menuHeight: screen.availableHeight + line - shift, imageWidth: 16)
        let panel = screen.openPanel(items)
        defer { panel.dismiss() }
        let view = panel.menuView
        let initial = try #require(view.rowScreenFrame(0, clippedToViewport: false))
        // The second downward tick corrects for the previous up arrow.
        for offset in [line - shift, -shift, line - shift] {
            #expect(view.scrollWheel(by: line))
            let row = try #require(view.rowScreenFrame(0, clippedToViewport: false))
            #expect(row.maxY == initial.maxY + offset)
            #expect(view.scrollWheel(by: -line))
            #expect(view.rowScreenFrame(0, clippedToViewport: false) == initial)
        }
    }

    @Test(arguments: [CGFloat(-5), -4, -2, 0, 10, 11, 24])
    func wheelAppliesTheArrowAfterGrowingToTheLastRows(extra: CGFloat) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let overflow = line + extra
        let items = makeItems(menuHeight: screen.availableHeight + overflow, imageWidth: 28)
        let panel = screen.openPanel(items, gap: 2 * line)
        defer { panel.dismiss() }

        func offset() throws -> CGFloat {
            let first = try #require(panel.menuView.rowScreenFrame(0, clippedToViewport: false))
            return first.maxY + style.padding - screen.top
        }

        // The first tick grows the menu by two lines. NSMenu can move past
        // either document edge by part of a line when accounting for the arrow.
        let view = panel.menuView
        #expect(view.scrollWheel(by: 3 * line))
        #expect(panel.frame.maxY == screen.top)
        let afterGrowth = try offset()
        #expect(afterGrowth == (extra <= 10 ? overflow : 2 * line))
        let top = NSPoint(x: screen.midX, y: screen.top - line / 2)
        let bottom = NSPoint(x: screen.midX, y: screen.bottom + line / 2)
        #expect(panel.edgeScrollDirection(at: top) == 0)
        #expect(panel.edgeScrollDirection(at: bottom) == 1)
        _ = view.scrollWheel(by: line)
        let afterCorrection = try offset()
        #expect(afterCorrection == (extra == -5 ? overflow : extra))
        #expect(panel.edgeScrollDirection(at: top) == (extra == -5 ? 0 : -1))
        #expect(panel.edgeScrollDirection(at: bottom) == 1)
        _ = view.scrollWheel(by: line)
        let atEnd = try offset()
        #expect(atEnd == overflow)
    }

    @Test(arguments: [false, true], [false, true])
    func keepsTheFirstRowVisibleForAnInitialScrollWithinThePadding(canGrow: Bool, exceedsPadding: Bool) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let overflow = style.padding + (exceedsPadding ? 1 : 0)
        // Reserve one line for the first row and one for the down arrow.
        let height = screen.availableHeight - style.padding - line * 2 + overflow
        let image = NSImage(size: NSSize(width: 20, height: height - style.rowContentVerticalPadding))
        var items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: 20)
        items[1] = .action("Target", image: image) { _ in }
        let panel = screen.openPanel(items, gap: canGrow ? line * 5 : 0)
        defer { panel.dismiss() }

        panel.selectRow(1, scroll: true)
        #expect(panel.frame.maxY == screen.top)
        let first = try #require(panel.menuView.rowScreenFrame(0, clippedToViewport: false))
        #expect(first.maxY == screen.top - style.padding + (exceedsPadding ? overflow : 0))
        if !exceedsPadding {
            let point = NSPoint(x: first.midX, y: first.midY)
            #expect(panel.rowIndex(at: point) == 0)
            // Returning to the top with the wheel does not make the same
            // reveal request consume enough space to show the up arrow.
            try #require(panel.menuView.scrollWheel(by: line))
            try #require(panel.menuView.scrollWheel(by: -line))
            #expect(!panel.menuView.scrollRowToVisible(1))
            #expect(panel.rowIndex(at: point) == 0)
        }
    }

    @Test(arguments: [CGFloat(0), 1, 4, 5, 6])
    func keepsClippedBottomPaddingThroughScrollingAndUpdatesThenResetsOnReopening(_ topClearance: CGFloat) throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        let padding = AlternativeMenuStyle.current.padding
        let clippedPadding = max(0, padding - topClearance)
        let point = NSPoint(
            x: screen.frame.midX,
            y: screen.frame.maxY - AlternativeMenuStyle.current.screenEdgeInset - topClearance
        )
        var items = [AlternativeMenuItem.action("First") { _ in }, .action("Last") { _ in }]
        panel.setItems(items, highlightsFirstItem: false)
        panel.open(at: point)
        let initialFrame = panel.frame
        let state = try #require(Mirror(reflecting: panel.menuView).descendant("state") as? AlternativeMenuViewState)
        _ = try #require(state.scrollView)
        let grow = try #require(panel.menuView.growMenuHeightBy)

        #expect(initialFrame.height == panel.menuView.preferredHeight - clippedPadding)
        #expect(!panel.menuView.scrollMenuItems(by: padding * 2))
        #expect(state.offset == 0)
        #expect(grow(padding) == 0)
        #expect(panel.frame == initialFrame)

        items.append(.action("Added") { _ in })
        panel.updateItems(items, highlightsFirstItem: false)
        #expect(panel.frame.height == panel.menuView.preferredHeight - clippedPadding)
        #expect(panel.frame.maxY == initialFrame.maxY)
        #expect(state.offset == 0)

        panel.dismiss()
        panel.setItems(items, highlightsFirstItem: false)
        panel.open(at: NSPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY))
        #expect(panel.frame.height == panel.menuView.preferredHeight)
    }

    @Test
    func cancellationFadesTheMenuChainWithoutBlinking() async throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let root = AlternativeMenuPanel()
        let child = AlternativeMenuPanel(acceptsKeyboard: false)
        let panels = [root, child]
        for panel in panels {
            panel.setItems([.action("Item") { _ in }], highlightsFirstItem: true)
        }
        root.open(at: NSPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY))
        child.openSubmenu(beside: root, rowFrame: try #require(root.menuView.rowScreenFrame(0)), prefersLeft: false)
        var completed = false
        let task = root.animateDismissal(fading: panels, blinksSelection: false) { completed = true }
        defer {
            task.cancel()
            panels.forEach { $0.dismiss() }
        }
        await task.value
        #expect(completed)
        for panel in panels {
            #expect(panel.alphaValue == 0)
            #expect(!panel.menuView.hidesSelection)
            #expect(panel.selection == 0)
        }
    }

    private func makeItems(menuHeight: CGFloat, imageWidth: CGFloat) -> [AlternativeMenuItem] {
        let style = AlternativeMenuStyle.current
        let rowsHeight = menuHeight - 2 * style.padding
        let count = Int(rowsHeight / style.minimumRowHeight) - 1
        let imageHeight = rowsHeight - CGFloat(count) * style.minimumRowHeight - style.rowContentVerticalPadding
        let image = NSImage(size: NSSize(width: imageWidth, height: imageHeight))
        var items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: count)
        items.append(.action("Last", image: image) { _ in })
        return items
    }

    private func makePanel(minimumWidth: CGFloat) throws -> AlternativeMenuPanel {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let header = AlternativeMenuHeader(height: 30, minimumWidth: minimumWidth) { EmptyView() }
        let panel = AlternativeMenuPanel(header: header)
        // Keep the panel hidden while associating it with a screen for updateItems.
        panel.setFrame(NSRect(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY, width: 1, height: 1), display: false)
        return panel
    }
}

@MainActor
struct MenuTestScreen {
    let midX: CGFloat
    let top: CGFloat
    let bottom: CGFloat
    let rowsPerScreen: Int
    var availableHeight: CGFloat { top - bottom }

    init() throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let style = AlternativeMenuStyle.current
        midX = screen.frame.midX
        top = screen.frame.maxY - style.screenEdgeInset
        bottom = screen.visibleFrame.minY + style.screenEdgeInset
        rowsPerScreen = Int(screen.frame.height / style.minimumRowHeight)
    }

    func anchor(gap: CGFloat = 0) -> NSPoint {
        NSPoint(x: midX, y: top - AlternativeMenuStyle.current.padding - gap)
    }

    fileprivate func openPanel(_ items: [AlternativeMenuItem], gap: CGFloat = 0) -> AlternativeMenuPanel {
        openPanel(items, at: anchor(gap: gap))
    }

    fileprivate func openPanel(_ items: [AlternativeMenuItem], bottomGap: CGFloat) -> AlternativeMenuPanel {
        openPanel(items, at: NSPoint(x: midX, y: bottom + bottomGap))
    }

    private func openPanel(_ items: [AlternativeMenuItem], at point: NSPoint) -> AlternativeMenuPanel {
        let panel = AlternativeMenuPanel()
        panel.setItems(items, highlightsFirstItem: false)
        panel.open(at: point)
        return panel
    }
}
