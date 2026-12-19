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
        try openChild(child, beside: root)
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
        try openChild(child, beside: root)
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

    @Test(arguments: [false, true], [CGFloat(0), 5, 6])
    func arrowsUseTheBottomIndicatorSpaceWhenApproachingTheLastRow(skipsRow: Bool, extraHeight: CGFloat) throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let last = Int(screen.frame.height / line) * 2
        let image = NSImage(size: NSSize(width: 16, height: line + extraHeight - style.rowContentVerticalPadding))
        let items = (0...last).map { index in
            AlternativeMenuItem.action(
                "Row", isEnabled: index >= last - (skipsRow ? 1 : 2), image: index == last ? image : nil
            ) { _ in }
        }
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        panel.setItems(items, highlightsFirstItem: false)
        panel.open(at: NSPoint(x: screen.frame.midX, y: screen.frame.maxY - style.screenEdgeInset - style.padding))

        let bottom = NSPoint(x: panel.frame.midX, y: panel.frame.minY + line / 2)
        let losesArrow = extraHeight <= style.padding
        panel.moveSelection(by: 1)
        if !skipsRow {
            #expect(panel.edgeScrollDirection(at: bottom) == (losesArrow ? 0 : 1))
            #expect(panel.rowIndex(at: bottom) == (losesArrow ? last - 1 : nil))
            panel.moveSelection(by: 1)
        }
        try #require(panel.selection == last - 1)
        let row = try #require(panel.menuView.rowScreenFrame(last - 1))
        #expect(row.minY == panel.frame.minY + (losesArrow ? 0 : line))
        #expect(panel.edgeScrollDirection(at: bottom) == 0)
        if skipsRow, losesArrow {
            // The disabled row revealed the selection without another scroll.
            panel.moveSelection(by: -1)
            #expect(panel.selection == last - 1)
            #expect(panel.menuView.rowScreenFrame(0) != nil)
        }
        panel.moveSelection(by: 1)
        #expect(panel.selection == last)
        #expect(panel.menuView.rowScreenFrame(last)?.minY == panel.frame.minY + style.padding)

        // A wheel tick back from the end restores the down arrow.
        #expect(panel.menuView.scrollWheel(by: -line))
        #expect(panel.edgeScrollDirection(at: bottom) == 1)
        #expect(panel.rowIndex(at: bottom) == nil)
    }

    @Test(arguments: [false, true])
    func revealingARowNearTheEndAccountsForThePreviousUpArrow(alreadyScrolled: Bool) throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let style = AlternativeMenuStyle.current
        let page = Int(screen.frame.height / style.minimumRowHeight)
        let last = 2 * page - 1
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        panel.setItems(Array(repeating: .action("Row") { _ in }, count: last + 1), highlightsFirstItem: false)
        panel.open(at: NSPoint(x: screen.frame.midX, y: screen.frame.maxY - style.screenEdgeInset - style.padding))
        if alreadyScrolled {
            panel.selectRow(page + 1, scroll: true)
        }
        panel.selectRow(last - 2, scroll: true)
        let bottom = NSPoint(x: panel.frame.midX, y: panel.frame.minY + style.minimumRowHeight / 2)
        #expect(panel.edgeScrollDirection(at: bottom) == (alreadyScrolled ? 0 : 1))
        panel.moveSelection(by: 1)
        let row = try #require(panel.menuView.rowScreenFrame(last - 1))
        #expect(row.minY == panel.frame.minY + (alreadyScrolled ? style.padding : style.minimumRowHeight))
    }

    @Test(arguments: [CGFloat(2), 5, 6, 17], [false, true])
    func returningToTheTopRestoresTheInitialDownArrow(clippedHeight: CGFloat, skipsFirst: Bool) throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let top = screen.frame.maxY - style.screenEdgeInset
        let available = top - screen.visibleFrame.minY - style.screenEdgeInset
        var items = makeItems(menuHeight: available + style.padding + clippedHeight, imageWidth: 16)
        if skipsFirst {
            items[0] = .action("Disabled", isEnabled: false) { _ in }
        }
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        panel.setItems(items, highlightsFirstItem: false)
        panel.open(at: NSPoint(x: screen.frame.midX, y: top - style.padding))
        let bottom = NSPoint(x: panel.frame.midX, y: panel.frame.minY + line / 2)
        let expected: CGFloat = clippedHeight > style.padding ? 1 : 0
        #expect(panel.edgeScrollDirection(at: bottom) == expected)
        panel.moveToEdge(bottom: true)
        #expect(panel.edgeScrollDirection(at: bottom) == 0)
        panel.moveToEdge(bottom: false)
        #expect(panel.selection == (skipsFirst ? 1 : 0))
        #expect(panel.edgeScrollDirection(at: bottom) == expected)
    }

    @Test
    func fractionalWheelTicksMoveWholeLinesInBothDirections() throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let style = AlternativeMenuStyle.current
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        let count = Int(screen.frame.height / style.minimumRowHeight) + 10
        panel.setItems(Array(repeating: .action("Row") { _ in }, count: count), highlightsFirstItem: false)
        panel.open(at: NSPoint(x: screen.frame.midX, y: screen.frame.maxY - style.screenEdgeInset - style.padding))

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
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let top = screen.frame.maxY - style.screenEdgeInset
        let bottom = screen.visibleFrame.minY + style.screenEdgeInset
        // Open above the anchor with 2½ lines of content still hidden.
        let anchor = bottom + 4 * line - style.padding - 1
        let height = top - anchor + 2.5 * line
        let items = makeItems(menuHeight: height, imageWidth: 20)
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        panel.setItems(items, highlightsFirstItem: false)
        panel.open(at: NSPoint(x: screen.frame.midX, y: anchor))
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

    @Test
    func aWheelTickCanRevealTheUpArrowWithoutMovingRowsAfterGrowth() throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let top = screen.frame.maxY - style.screenEdgeInset
        let count = Int(screen.frame.height / line) * 2
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        panel.setItems(Array(repeating: .action("Row") { _ in }, count: count), highlightsFirstItem: false)
        panel.open(at: NSPoint(x: screen.frame.midX, y: top - style.padding - 2 * line))
        let view = panel.menuView
        try #require(view.scrollWheel(by: 3 * line))
        try #require(panel.frame.maxY == top)
        let point = NSPoint(x: panel.frame.midX, y: top - line / 2)
        let row = try #require(view.rowScreenFrame(4))
        #expect(panel.edgeScrollDirection(at: point) == 0)
        #expect(panel.rowIndex(at: point) == 2)
        #expect(view.scrollWheel(by: line))
        #expect(view.rowScreenFrame(4) == row)
        #expect(panel.edgeScrollDirection(at: point) == -1)
        #expect(panel.rowIndex(at: point) == nil)
    }

    @Test(arguments: [CGFloat(10), 11, 24, 25], [false, true])
    func endConsumesTheWheelAdjustmentOnlyOnce(overflow: CGFloat, pagesUp: Bool) throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let top = screen.frame.maxY - style.screenEdgeInset
        let available = top - screen.visibleFrame.minY - style.screenEdgeInset
        let items = makeItems(menuHeight: available + overflow, imageWidth: 16)
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        panel.setItems(items, highlightsFirstItem: false)
        panel.open(at: NSPoint(x: screen.frame.midX, y: top - style.padding))
        let view = panel.menuView
        try #require(view.scrollWheel(by: line))
        try #require(view.scrollWheel(by: -line))
        let upArrow = NSPoint(x: panel.frame.midX, y: top - line / 2)
        let downArrow = NSPoint(x: panel.frame.midX, y: panel.frame.minY + line / 2)
        try #require(panel.edgeScrollDirection(at: upArrow) == 0)
        if pagesUp {
            #expect(view.scrollPage(down: false) == 0)
        }
        // The first End may show the up arrow without moving the rows.
        let last = items.count - 1
        let adjustment = overflow > 2 * style.padding ? line : 0
        for correction in [adjustment, 0] {
            panel.moveToEdge(bottom: true)
            #expect(panel.selection == last)
            #expect(panel.edgeScrollDirection(at: upArrow) == -1)
            #expect(panel.edgeScrollDirection(at: downArrow) == 0)
            let row = try #require(view.rowScreenFrame(last, clippedToViewport: false))
            #expect(row.minY == panel.frame.minY + style.padding - correction)
        }
    }

    @Test(arguments: [CGFloat(1), 2, 4])
    func reversingTheWheelRestoresRowsShiftedIntoTheTopPadding(shift: CGFloat) throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let top = screen.frame.maxY - style.screenEdgeInset
        let available = top - screen.visibleFrame.minY - style.screenEdgeInset
        let items = makeItems(menuHeight: available + line - shift, imageWidth: 16)
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        panel.setItems(items, highlightsFirstItem: false)
        panel.open(at: NSPoint(x: screen.frame.midX, y: top - style.padding))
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
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let top = screen.frame.maxY - style.screenEdgeInset
        let available = top - screen.visibleFrame.minY - style.screenEdgeInset
        let overflow = line + extra
        let items = makeItems(menuHeight: available + overflow, imageWidth: 28)
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        panel.setItems(items, highlightsFirstItem: false)
        panel.open(at: NSPoint(x: screen.frame.midX, y: top - style.padding - 2 * line))

        func offset() throws -> CGFloat {
            let first = try #require(panel.menuView.rowScreenFrame(0, clippedToViewport: false))
            return first.maxY + style.padding - top
        }

        // The first tick grows the menu by two lines. NSMenu can move past
        // either document edge by part of a line when accounting for the arrow.
        let view = panel.menuView
        #expect(view.scrollWheel(by: 3 * line))
        #expect(panel.frame.maxY == top)
        let afterGrowth = try offset()
        #expect(afterGrowth == (extra <= 10 ? overflow : 2 * line))
        _ = view.scrollWheel(by: line)
        let afterCorrection = try offset()
        #expect(afterCorrection == (extra == -5 ? overflow : extra))
        _ = view.scrollWheel(by: line)
        let atEnd = try offset()
        #expect(atEnd == overflow)
    }

    @Test(arguments: [false, true], [false, true])
    func keepsTheFirstRowVisibleForAnInitialScrollWithinThePadding(canGrow: Bool, exceedsPadding: Bool) throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let panel = AlternativeMenuPanel()
        defer { panel.dismiss() }
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let available = screen.frame.maxY - screen.visibleFrame.minY - style.screenEdgeInset * 2
        let overflow = style.padding + (exceedsPadding ? 1 : 0)
        // Reserve one line for the first row and one for the down arrow.
        let height = available - style.padding - line * 2 + overflow
        let image = NSImage(size: NSSize(width: 20, height: height - style.rowContentVerticalPadding))
        var items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: 20)
        items[1] = .action("Target", image: image) { _ in }
        panel.setItems(items, highlightsFirstItem: false)
        let top = screen.frame.maxY - style.screenEdgeInset
        panel.open(at: NSPoint(x: screen.frame.midX, y: top - style.padding - (canGrow ? line * 5 : 0)))

        panel.selectRow(1, scroll: true)
        #expect(panel.frame.maxY == top)
        let first = try #require(panel.menuView.rowScreenFrame(0, clippedToViewport: false))
        #expect(first.maxY == top - style.padding + (exceedsPadding ? overflow : 0))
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
        try openChild(child, beside: root)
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

    private func openChild(_ child: AlternativeMenuPanel, beside root: AlternativeMenuPanel) throws {
        let row = try #require(root.menuView.rowScreenFrame(0))
        child.openSubmenu(beside: root, rowFrame: row, prefersLeft: false)
        #expect(child.frame.maxY == root.frame.maxY)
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
