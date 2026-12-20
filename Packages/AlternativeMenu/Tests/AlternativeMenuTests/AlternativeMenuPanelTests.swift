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
struct AlternativeMenuPanelTests {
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
