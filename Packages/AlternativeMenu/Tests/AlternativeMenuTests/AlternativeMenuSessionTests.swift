// swiftlint:disable file_length

//
//  AlternativeMenuSessionTests.swift
//  AlternativeMenu
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import SwiftUI
import Testing

@testable import AlternativeMenu

@MainActor
@Suite(.serialized)
struct AlternativeMenuSessionTests { // swiftlint:disable:this type_body_length
    @Test
    func usesOneFontForItemUpdatesAndChildrenUntilReopened() throws {
        let items: [AlternativeMenuItem] = [
            .submenu("Parent", menu: .init(items: [.action("Child") { _ in }]))
        ]
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }
        let defaultHeight = try #require(root.menuView.rowScreenFrame(0)).height
        let font = NSFont.menuFont(ofSize: 32)
        session.present(at: root.frame.origin, menu: .init(items: items, font: font))
        let largeHeight = try #require(root.menuView.rowScreenFrame(0)).height
        #expect(largeHeight > defaultHeight)

        session.updateItems(items, highlightsFirstItem: true)
        let parent = try #require(root.menuView.menuAccessibilityView.accessibilityChildren()?.first as? NSAccessibilityElement)
        #expect(parent.accessibilityPerformPress())
        let child = try #require(visibleSubmenu(of: root))
        #expect(root.menuView.rowScreenFrame(0)?.height == largeHeight)
        #expect(child.menuView.rowScreenFrame(0)?.height == largeHeight)

        session.present(at: root.frame.origin, menu: .init(items: items))
        #expect(root.menuView.rowScreenFrame(0)?.height == defaultHeight)
    }

    @Test(arguments: [0, 1, 2])
    func retainsEnteredSubmenusWhenThePointerLeaves(enteredDepth: Int) throws {
        let (session, root) = try presentMenu([
            .submenu("Parent", menu: .init(items: [
                .submenu("Child", menu: .init(items: [.action("Grandchild") { _ in }]))
            ])),
            .action("Next") { _ in }
        ], highlightsFirstItem: true)
        defer { session.dismiss() }
        let parentItem = try #require(root.menuView.menuAccessibilityView.accessibilityChildren()?.first as? NSAccessibilityElement)
        #expect(parentItem.accessibilityPerformPress())
        let child = try #require(visibleSubmenu(of: root))
        func movePointer(to point: NSPoint) throws {
            try sendMouse(.mouseMoved, at: point, to: root)
        }
        let childRow = try #require(child.menuView.rowScreenFrame(0))
        if enteredDepth >= 1 {
            try movePointer(to: NSPoint(x: childRow.midX, y: childRow.midY))
        }
        child.selectRow(0)
        let childItem = try #require(child.menuView.menuAccessibilityView.accessibilityChildren()?.first as? NSAccessibilityElement)
        #expect(childItem.accessibilityPerformPress())
        let grandchild = try #require(visibleSubmenu(of: child))
        let grandchildRow = try #require(grandchild.menuView.rowScreenFrame(0))
        if enteredDepth == 2 {
            try movePointer(to: NSPoint(x: grandchildRow.midX, y: grandchildRow.midY))
        }

        let outside = NSPoint(x: root.frame.minX - 100, y: root.frame.minY - 100)
        for step in 0..<2 {
            try movePointer(to: NSPoint(x: outside.x - CGFloat(step), y: outside.y))

            #expect(root.isVisible)
            #expect(child.isVisible == (enteredDepth >= 1))
            #expect(grandchild.isVisible == (enteredDepth == 2))
            #expect(root.selection == (enteredDepth >= 1 ? 0 : nil))
            #expect(root.menuView.expandedRow == (enteredDepth >= 1 ? 0 : nil))
            if enteredDepth >= 1 {
                #expect(child.selection == (enteredDepth == 2 ? 0 : nil))
                #expect(child.menuView.expandedRow == (enteredDepth == 2 ? 0 : nil))
            }
            if enteredDepth == 2 {
                #expect(grandchild.selection == nil)
            }
        }

        let nextRow = try #require(root.menuView.rowScreenFrame(1))
        // Move away from the child within the row to finish diagonal-navigation grace.
        let approachOffset: CGFloat = child.frame.minX < root.frame.minX ? -1 : 1
        try movePointer(to: NSPoint(x: nextRow.midX + approachOffset, y: nextRow.midY))
        try movePointer(to: NSPoint(x: nextRow.midX, y: nextRow.midY))
        #expect(root.selection == 1)
        #expect(!child.isVisible)
        #expect(!grandchild.isVisible)

        #expect(parentItem.accessibilityPerformPress())
        try #require(root.menuView.expandedRow == 0)
        try movePointer(to: outside)
        #expect(root.menuView.expandedRow == nil)
    }

    @Test(arguments: [false, true], [CGFloat(1), 5, 6, 10])
    func hoveringTheBottomArrowFinishesScrollingThroughTheFooter(fullHeight: Bool, remainder: CGFloat) async throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let height = fullHeight ? screen.availableHeight : 6 * line
        // After one tick, only the footer or a few points of the last row remain.
        let rowsHeight = height + line + remainder - 2 * style.padding
        let last = Int(rowsHeight / line) - 1
        let imageHeight = rowsHeight - CGFloat(last) * line - style.rowContentVerticalPadding
        let image = NSImage(size: NSSize(width: 16, height: imageHeight))
        var items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: last)
        items.append(.action("Last", image: image) { _ in })
        let anchor = NSPoint(x: screen.midX, y: screen.bottom + height - style.padding)
        let (session, root) = try presentMenu(items, at: anchor)
        defer { session.dismiss() }
        let point = NSPoint(x: root.frame.midX, y: screen.bottom + line / 2)
        try #require(root.edgeScrollDirection(at: point) == 1)
        try sendMouse(.mouseMoved, at: point, to: root)
        let deadline = ContinuousClock.now + .seconds(2)
        while root.selection == nil, .now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(root.selection == last)
        #expect(root.edgeScrollDirection(at: point) == 0)
        let row = try #require(root.menuView.rowScreenFrame(last, clippedToViewport: false))
        #expect(row.minY == screen.bottom + style.padding)
    }

    @Test(arguments: [(0, CGFloat(8), Int?.none), (1, 0, nil), (1, 8, 9), (1, 10, 10)])
    func returnAfterHoverGrowthUsesTheTrackedRow(_ sample: (lines: Int, excess: CGFloat, expected: Int?)) async throws { // swiftlint:disable:this large_tuple
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        var performed: Int?
        let items = (0...10).map { (index: Int) in
            AlternativeMenuItem.action("Row \(index)") { _ in performed = index }
        }
        // End each run with the pointer on row 10. NSMenu can still be tracking
        // row 9 or no row, depending on how much of the last tick grew the panel.
        let rows = CGFloat(items.count - sample.lines - 1)
        let gap = rows * style.minimumRowHeight + style.padding + sample.excess
        let (session, root) = try presentMenu(items, at: NSPoint(x: screen.midX, y: screen.bottom + gap))
        defer { session.dismiss() }
        let point = NSPoint(x: root.frame.midX, y: screen.bottom + 8)
        try #require(root.edgeScrollDirection(at: point) == 1)
        try sendMouse(.mouseMoved, at: point, to: root)
        let deadline = ContinuousClock.now + .seconds(2)
        while Mirror(reflecting: session).descendant("edgeScrollTask") is Task<Void, Never>, .now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(root.rowIndex(at: point) == 10)
        #expect(root.selection == sample.expected)
        try sendKey(.carriageReturn, code: 36, to: root)
        try await waitForDismissal(session)
        #expect(performed == sample.expected)
    }

    @Test(arguments: [false, true])
    func hoveringTheArrowTracksTheRowRevealedUnderThePointer(hasSubmenu: Bool) async throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let anchor = NSPoint(x: screen.midX, y: screen.bottom + 6 * style.minimumRowHeight + 1)
        var items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: 10)
        let last = items.count
        items.append(hasSubmenu
            ? .submenu("Parent", menu: .init(items: [.action("Child") { _ in }]))
            : .action("Last", toolTip: "Help") { _ in })
        let (session, root) = try presentMenu(items, at: anchor)
        defer { session.dismiss() }
        let point = NSPoint(x: root.frame.midX, y: screen.bottom + 8)
        try #require(root.edgeScrollDirection(at: point) == 1)
        try sendMouse(.mouseMoved, at: point, to: root)

        if hasSubmenu {
            try await waitForSubmenu(at: last, in: root)
            let child = try #require(visibleSubmenu(of: root))
            #expect(child.selection == nil)
        } else {
            let deadline = ContinuousClock.now + .seconds(2)
            while root.selection == nil, .now < deadline {
                try await Task.sleep(for: .milliseconds(5))
            }
            #expect(pendingTooltip(in: root) != nil)
        }
        #expect(root.selection == last)
    }

    @Test
    func mouseMovementAtTheSamePositionRestoresTheHoveredRow() throws {
        let (session, root) = try presentMenu([.action("Item") { _ in }])
        defer { session.dismiss() }
        try hoverRow(0, in: root)
        try #require(root.selection == 0)

        // Reproduce the initial unselected state without moving the system pointer.
        root.selectRow(nil)
        try hoverRow(0, in: root)
        #expect(root.selection == 0)
    }

    @Test(arguments: [false, true], [false, true])
    func accessibilityScrollingTracksTheOpeningPointerUntilKeyboardNavigation(navigates: Bool, growsOnly: Bool) async throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let style = AlternativeMenuStyle.current
        let root = AlternativeMenuPanel()
        let top = growsOnly ? screen.visibleFrame.midY : screen.frame.maxY - style.screenEdgeInset - style.padding
        let anchor = NSPoint(x: screen.frame.midX, y: top)
        let pointer = NSPoint(x: anchor.x + (root.isRightToLeft ? -10 : 10), y: top - 3.5 * style.minimumRowHeight)
        let session = AlternativeMenuSession(root: root, mouseLocation: { pointer })
        defer { session.dismiss() }
        var performed: Int?
        let count = Int(screen.frame.height / style.minimumRowHeight) * 2
        session.present(at: anchor, menu: .init(items: (0..<count).map { index in
            .action("Row") { _ in performed = index }
        }))
        try #require(root.rowIndex(at: pointer) == 3)
        try #require(root.selection == nil)
        if navigates {
            try sendKey(.downArrow, code: 125, to: root)
        }
        let target = growsOnly ? Int(0.75 * screen.visibleFrame.height / style.minimumRowHeight) : count - 1
        let rows = try #require(root.menuView.menuAccessibilityView.accessibilityChildren() as? [NSAccessibilityElement])
        try #require(root.menuView.rowScreenFrame(target) == nil)
        rows[target].setAccessibilitySelected(true)
        let hovered = try #require(root.rowIndex(at: pointer))
        try #require(hovered != 3 && hovered != target)
        let expected = navigates || growsOnly ? target : hovered
        #expect(root.selection == expected)
        try sendKey(.carriageReturn, code: 36, to: root)
        try await waitForDismissal(session)
        #expect(performed == expected)
    }

    @Test(arguments: [false, true])
    func accessibilityRechecksTheSameHoveredRowWhenTheUpArrowAppears(scrolls: Bool) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let overflow = style.padding + (scrolls ? 1 : 0)
        let height = screen.availableHeight - style.padding - 6 * line + overflow
        let image = NSImage(size: NSSize(width: 16, height: height - style.rowContentVerticalPadding))
        var items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: 12)
        items[5] = .action("Target", image: image) { _ in }
        let root = AlternativeMenuPanel()
        let session = AlternativeMenuSession(root: root)
        defer { session.dismiss() }
        session.present(at: screen.anchor(), menu: .init(items: items))
        let row = try #require(root.menuView.rowScreenFrame(3))
        let point = NSPoint(x: row.midX, y: row.midY)
        try sendMouse(.mouseMoved, at: point, to: root)
        try #require(root.selection == 3)
        let rows = try #require(root.menuView.menuAccessibilityView.accessibilityChildren() as? [NSAccessibilityElement])
        rows[5].setAccessibilitySelected(true)
        #expect(root.menuView.rowScreenFrame(3)?.midY == row.midY + (scrolls ? overflow : 0))
        #expect(root.rowIndex(at: point) == 3)
        #expect(root.selection == (scrolls ? 3 : 5))
    }

    @Test(arguments: [false, true])
    func accessibilitySelectionBetweenScrollArrowsKeepsTheRequestedAction(startsWithWheel: Bool) async throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let page = screen.rowsPerScreen
        let root = AlternativeMenuPanel()
        let session = AlternativeMenuSession(root: root)
        defer { session.dismiss() }
        var performed: Int?
        session.present(
            at: screen.anchor(),
            menu: .init(items: (0..<(3 * page)).map { index in .action("Row") { _ in performed = index } })
        )
        let rows = try #require(root.menuView.menuAccessibilityView.accessibilityChildren() as? [NSAccessibilityElement])
        let row = try #require(root.menuView.rowScreenFrame(3))
        let point = NSPoint(x: row.midX, y: row.midY)
        if startsWithWheel {
            try sendScroll(-Int64(style.minimumRowHeight), phase: .changed, at: point, to: root)
            try #require(root.menuView.rowScreenFrame(4) == row)
            try sendMouse(.mouseMoved, at: point, to: root)
        } else {
            try sendMouse(.mouseMoved, at: point, to: root)
            rows[page + 3].setAccessibilitySelected(true)
        }
        let firstHover = try #require(root.rowIndex(at: point))
        try #require(root.selection == firstHover)
        let target = 2 * page
        try #require(root.menuView.rowScreenFrame(target) == nil)
        rows[target].setAccessibilitySelected(true)
        let nextHover = try #require(root.rowIndex(at: point))
        try #require(nextHover != firstHover && nextHover != target)
        #expect(root.selection == target)
        try sendKey(.carriageReturn, code: 36, to: root)
        try await waitForDismissal(session)
        #expect(performed == target)
    }

    @Test(arguments: [false, true])
    func accessibilityAfterWheelReversalConfirmsTheRowUnderThePointer(overshoots: Bool) async throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let count = screen.rowsPerScreen * 3
        let root = AlternativeMenuPanel()
        let session = AlternativeMenuSession(root: root)
        defer { session.dismiss() }
        var performed: Int?
        session.present(
            at: screen.anchor(),
            menu: .init(items: (0..<count).map { index in .action("Row") { _ in performed = index } })
        )
        let point = NSPoint(x: root.frame.midX, y: root.frame.minY + style.padding + 3.5 * line)
        try sendMouse(.mouseMoved, at: point, to: root)
        try sendScroll(-Int64(line), phase: .changed, at: point, to: root)
        try #require(root.menuView.rowScreenFrame(0) == nil)
        try sendScroll(Int64(line) * (overshoots ? 2 : 1), phase: .changed, at: point, to: root)
        try #require(root.menuView.rowScreenFrame(0) != nil)
        let target = count - 10
        let rows = try #require(root.menuView.menuAccessibilityView.accessibilityChildren() as? [NSAccessibilityElement])
        rows[target].setAccessibilitySelected(true)
        let expected = target - (overshoots ? 2 : 3)
        #expect(root.rowIndex(at: point) == expected)
        #expect(root.selection == expected)
        try sendKey(.carriageReturn, code: 36, to: root)
        try await waitForDismissal(session)
        #expect(performed == expected)
    }

    @Test(arguments: [false, true])
    func revealingTheLastItemTracksOnlyRowsWithinThePreviousHeight(inside: Bool) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let root = AlternativeMenuPanel()
        let pointer = NSPoint(x: screen.midX + (root.isRightToLeft ? -10 : 10), y: screen.bottom + style.padding + 3.5 * line)
        let session = AlternativeMenuSession(root: root, mouseLocation: { pointer })
        defer { session.dismiss() }
        // Vary the opening height by one point at the top of the fourth row from the end.
        let gap = style.padding + 4 * line - (inside ? 1 : 0)
        let anchor = screen.anchor(gap: gap)
        let count = screen.rowsPerScreen * 2
        session.present(at: anchor, menu: .init(items: Array(repeating: .action("Row") { _ in }, count: count)))
        let last = try #require(root.menuView.menuAccessibilityView.accessibilityChildren()?.last as? NSAccessibilityElement)
        last.setAccessibilitySelected(true)
        #expect(root.rowIndex(at: pointer) == count - 4)
        #expect(root.selection == (inside ? count - 4 : count - 1))
    }

    @Test(arguments: [false, true])
    func accessibilitySelectionRefreshesTheTooltipWhenRowsMove(selectsThroughMenu: Bool) throws {
        let screen = try MenuTestScreen()
        let root = AlternativeMenuPanel()
        let session = AlternativeMenuSession(root: root)
        defer { session.dismiss() }
        var items = Array(repeating: AlternativeMenuItem.action("Row", toolTip: "New help") { _ in }, count: 500)
        items[2] = .action("Original", toolTip: "Original help") { _ in }
        session.present(
            at: screen.anchor(),
            menu: .init(items: items)
        )
        let menu = root.menuView.menuAccessibilityView
        let rows = try #require(menu.accessibilityChildren() as? [NSAccessibilityElement])
        let last = try #require(rows.last)
        let frame = try #require(root.menuView.rowScreenFrame(2))
        let point = NSPoint(x: frame.midX, y: frame.midY)
        try sendMouse(.mouseMoved, at: point, to: root)
        let original = try #require(pendingTooltip(in: root))
        rows[2].setAccessibilitySelected(true)
        #expect(!original.isCancelled)

        if selectsThroughMenu {
            menu.setAccessibilitySelectedChildren([last])
            #expect(last.isAccessibilitySelected())
            #expect(root.rowIndex(at: point) == 2)
            #expect(pendingTooltip(in: root) == nil)
        } else {
            last.setAccessibilitySelected(true)
            let hovered = try #require(root.rowIndex(at: point))
            #expect(hovered != 2)
            #expect(rows[hovered].isAccessibilitySelected())
            #expect(pendingTooltip(in: root) != nil)
        }
        #expect(original.isCancelled)
    }

    @Test(arguments: [false, true])
    func accessibilityRequestsDismissVisibleTooltipsWithoutRestartingTheDelay(sectionHeader: Bool) async throws {
        let screen = try MenuTestScreen()
        let middle = screen.rowsPerScreen * 2
        let hovered = middle - 8
        var items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: 500)
        let unavailable: AlternativeMenuItem = sectionHeader ? .sectionHeader("Section") : .action("Disabled", isEnabled: false) { _ in }
        items[middle - 1] = unavailable
        items[middle + 2] = unavailable
        let (session, root) = try presentMenu(items, at: screen.anchor())
        defer { session.dismiss() }
        let menu = root.menuView.menuAccessibilityView
        let rows = try #require(menu.accessibilityChildren() as? [NSAccessibilityElement])
        rows[middle].setAccessibilitySelected(true)
        try hoverRow(hovered, in: root)
        let before = try #require(root.menuView.rowScreenFrame(hovered))
        // Keep the physical pointer inside the tooltip target without moving it.
        let frame = NSScreen.screens.reduce(root.frame) { $0.union($1.frame) }
        root.toolTip.schedule("Help", beside: root, rowFrame: frame)
        let pending = try #require(pendingTooltip(in: root))
        rows[middle - 1].setAccessibilitySelected(true)
        #expect(!pending.isCancelled)
        await pending.value
        // The native tooltip manager is optional on other macOS versions.
        guard let anchor = Mirror(reflecting: root.toolTip).descendant("nativeToolTip", "some", "anchor") as? NSView else { return }
        try #require(anchor.window === root)
        rows[hovered].setAccessibilitySelected(true)
        #expect(anchor.window === root)
        if sectionHeader {
            menu.setAccessibilitySelectedChildren([rows[middle - 1]])
        } else {
            rows[middle - 1].setAccessibilitySelected(true)
        }
        #expect(root.selection == hovered)
        #expect(anchor.window == nil)
        root.toolTip.schedule("Help", beside: root, rowFrame: frame)
        #expect(anchor.window == nil)
        root.toolTip.schedule("Next", beside: root, rowFrame: frame)
        #expect(anchor.window === root)
        rows[middle + 2].setAccessibilitySelected(true)
        #expect(root.selection == hovered)
        #expect(root.menuView.rowScreenFrame(hovered) != before)
        #expect(anchor.window == nil)
        // The same frame and text may now belong to a different row.
        root.toolTip.schedule("Next", beside: root, rowFrame: frame)
        #expect(anchor.window === root)
        menu.setAccessibilitySelectedChildren([rows[middle]])
        #expect(anchor.window == nil)
        root.toolTip.schedule("Again", beside: root, rowFrame: frame)
        #expect(anchor.window === root)
    }

    @Test(arguments: [false, true])
    func pressingUnavailableRowsRevealsThemAndDismissesOnlyForLeaves(header: Bool) async throws {
        let count = try MenuTestScreen().rowsPerScreen * 2
        var performed = false
        let action = AlternativeMenuItem.action("Row") { _ in performed = true }
        let leaf: AlternativeMenuItem = header ? .sectionHeader("Results") : .action("Disabled", isEnabled: false) { _ in performed = true }
        let parent = AlternativeMenuItem.submenu("Parent", menu: .init(items: [action]), isEnabled: false)
        let (session, root) = try presentMenu([leaf] + Array(repeating: action, count: count) + [parent])
        defer { session.dismiss() }
        let rows = try #require(root.menuView.menuAccessibilityView.accessibilityChildren() as? [NSAccessibilityElement])
        let press = #selector(NSAccessibilityElement.accessibilityPerformPress)
        try sendKey(.downArrow, code: 125, to: root)
        try #require(root.menuView.rowScreenFrame(count + 1) == nil)
        let last = try #require(rows.last)
        #expect(last.isAccessibilitySelectorAllowed(press))
        #expect(!last.accessibilityPerformPress())
        #expect(root.menuView.rowScreenFrame(count + 1) != nil)
        #expect(root.selection == 1)
        #expect(visibleSubmenu(of: root) == nil)
        #expect(session.isVisible)

        #expect(rows[0].isAccessibilitySelectorAllowed(press))
        #expect(!rows[0].accessibilityPerformPress())
        #expect(root.menuView.rowScreenFrame(0) != nil)
        try await waitForDismissal(session)
        #expect(!performed)
    }

    @Test
    func selectingASectionHeaderThroughTheMenuKeepsTheActiveSubmenu() throws {
        let childItems: [AlternativeMenuItem] = [.action("One") { _ in }, .action("Two") { _ in }]
        let (session, root) = try presentMenu([
            .submenu("Parent", menu: .init(items: childItems)),
            .action("Next") { _ in },
            .sectionHeader("Results"),
            .action("Result") { _ in }
        ])
        defer { session.dismiss() }
        try sendKey(.downArrow, code: 125, to: root)
        try sendSubmenuArrow(opening: true, to: root)
        let child = try #require(visibleSubmenu(of: root))
        let menu = root.menuView.menuAccessibilityView
        let rows = try #require(menu.accessibilityChildren() as? [NSAccessibilityElement])
        menu.setAccessibilitySelectedChildren([rows[2]])
        #expect(root.selection == 0)
        #expect(child.isVisible)
        try sendKey(.downArrow, code: 125, to: root)
        #expect(child.selection == 1)
    }

    @Test(arguments: [false, true])
    func selectingASectionHeaderDirectlyRevealsItAndClosesTheChild(down: Bool) throws {
        let count = try MenuTestScreen().rowsPerScreen * 2
        let parent = down ? 0 : count - 1
        let header = down ? count - 1 : 0
        var items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: count)
        items[parent] = .submenu("Parent", menu: .init(items: [.action("Child") { _ in }]))
        items[header] = .sectionHeader("Results")
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }
        try sendVerticalArrow(down: down, to: root)
        try sendSubmenuArrow(opening: true, to: root)
        let child = try #require(visibleSubmenu(of: root))
        let rows = try #require(root.menuView.menuAccessibilityView.accessibilityChildren() as? [NSAccessibilityElement])
        try #require(root.menuView.rowScreenFrame(header) == nil)

        rows[header].setAccessibilitySelected(true)
        #expect(root.menuView.rowScreenFrame(header) == rows[header].accessibilityFrame())
        #expect(root.selection == parent)
        #expect(!child.isVisible)
        try sendVerticalArrow(down: down, to: root)
        #expect(root.selection == parent + (down ? 1 : -1))
    }

    @Test(arguments: [false, true], [false, true])
    func reselectingAnAccessibleParentKeepsTheChildActiveOnlyWhileAnchored(throughMenu: Bool, offscreen: Bool) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let index = Int(screen.availableHeight / style.minimumRowHeight) + (offscreen ? 5 : -5)
        let image = NSImage(size: NSSize(width: 16, height: style.minimumRowHeight * 10))
        var items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: index + 15)
        items[index] = .submenu("Parent", menu: .init(items: [.action("One") { _ in }, .action("Two") { _ in }]), image: image)
        let root = AlternativeMenuPanel()
        let session = AlternativeMenuSession(root: root)
        defer { session.dismiss() }
        session.present(at: NSPoint(x: screen.midX, y: screen.top), menu: .init(items: items))
        let menu = root.menuView.menuAccessibilityView
        let rows = try #require(menu.accessibilityChildren() as? [NSAccessibilityElement])
        let parent = rows[index]
        menu.setAccessibilitySelectedChildren([parent])
        try sendSubmenuArrow(opening: true, to: root)
        let child = try #require(visibleSubmenu(of: root))
        try #require(child.selection == 0)
        let visible = root.menuView.rowScreenFrame(index)
        try #require((visible == nil) == offscreen)

        if throughMenu {
            menu.setAccessibilitySelectedChildren([parent])
        } else {
            parent.setAccessibilitySelected(true)
        }
        #expect(root.selection == index)
        if offscreen {
            #expect(!child.isVisible)
            #expect(root.menuView.isSelectionEmphasized)
            #expect((root.menuView.rowScreenFrame(index) == nil) == throughMenu)
        } else {
            #expect(root.menuView.rowScreenFrame(index) == visible)
            try sendKey(.downArrow, code: 125, to: root)
            #expect(child.isVisible)
            #expect(child.selection == 1)
        }
    }

    @Test(arguments: [false, true], [false, true])
    func revealingADisabledRowPreservesKeyboardNavigation(down: Bool, replacesSelection: Bool) throws {
        let count = try MenuTestScreen().rowsPerScreen * 3
        let disabled = down ? count - 1 : 0
        let (session, root) = try presentMenu((0..<count).map { index in
            .action("Row", isEnabled: index != disabled) { _ in }
        })
        defer { session.dismiss() }
        let menu = root.menuView.menuAccessibilityView
        let rows = try #require(menu.accessibilityChildren() as? [NSAccessibilityElement])
        let first = down ? 0 : count - 1
        let next = down ? 1 : count - 2
        try sendVerticalArrow(down: down, to: root)
        try #require(root.selection == first)
        if replacesSelection {
            menu.setAccessibilitySelectedChildren([rows[next]])
        }
        rows[disabled].setAccessibilitySelected(true)
        #expect(root.menuView.rowScreenFrame(disabled) != nil)
        #expect(root.selection == (replacesSelection ? nil : first))
        try sendVerticalArrow(down: down, to: root)
        #expect(root.selection == (replacesSelection ? first : next))
    }

    enum ReselectionScroll: CaseIterable {
        case none, partial, awayAndBack
    }

    @Test(arguments: [0, 2, 3], ReselectionScroll.allCases)
    func accessibilityReselectionRemembersKeyboardRowsOnTheCurrentPage(index: Int, scroll: ReselectionScroll) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let count = 2 * screen.rowsPerScreen
        var items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: count)
        items.append(.action("Disabled", isEnabled: false) { _ in })
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }
        let menu = root.menuView.menuAccessibilityView
        let rows = try #require(menu.accessibilityChildren() as? [NSAccessibilityElement])

        menu.setAccessibilitySelectedChildren([rows[0]])
        root.moveSelection(by: 1)
        root.moveSelection(by: 1)
        try #require(root.selection == 2)
        let keepsSelection: Bool
        switch scroll {
        case .none:
            keepsSelection = index <= 2
        case .partial:
            // The first row scrolls away but the third stays in the window.
            rows[Int(screen.availableHeight / style.minimumRowHeight)].setAccessibilitySelected(true)
            try #require(root.menuView.rowScreenFrame(0) == nil)
            keepsSelection = index == 2
        case .awayAndBack:
            root.moveToEdge(bottom: true)
            try #require(root.menuView.rowScreenFrame(0) == nil)
            root.moveToEdge(bottom: false)
            keepsSelection = false
        }
        menu.setAccessibilitySelectedChildren([rows[4]])
        menu.setAccessibilitySelectedChildren([rows[index]])
        try #require(root.selection == index)
        rows[count].setAccessibilitySelected(true)
        #expect(root.menuView.rowScreenFrame(count) != nil)
        #expect(root.selection == (keepsSelection ? index : nil))
        root.moveSelection(by: 1)
        #expect(root.selection == (keepsSelection ? index + 1 : 0))
    }

    @Test(arguments: [false, true], [false, true])
    func submenuEntryPreservesKeyboardSelectionInBothPanels(inChild: Bool, fromKeyboard: Bool) throws {
        let count = try MenuTestScreen().rowsPerScreen * 2
        var items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: count)
        items.append(.action("Disabled", isEnabled: false) { _ in })
        items[0] = .submenu("Parent", menu: .init(items: items))
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }
        let menu = root.menuView.menuAccessibilityView
        let parent = try #require(menu.accessibilityChildren()?.first as? NSAccessibilityElement)
        if fromKeyboard {
            menu.setAccessibilitySelectedChildren([parent])
            try sendSubmenuArrow(opening: true, to: root)
        } else {
            try #require(parent.accessibilityPerformPress())
        }
        let child = try #require(visibleSubmenu(of: root))
        let panel = inChild ? child : root
        let disabled = try #require(panel.menuView.menuAccessibilityView.accessibilityChildren()?.last as? NSAccessibilityElement)
        try #require(panel.selection == 0)
        disabled.setAccessibilitySelected(true)
        #expect(panel.menuView.rowScreenFrame(count) != nil)
        #expect(panel.selection == (fromKeyboard ? 0 : nil))
    }

    @Test(arguments: [false, true])
    func firstClickRequiresPointerMovementToActivate(movesPointer: Bool) async throws {
        var activations: [NSEvent.ModifierFlags] = []
        let (session, root) = try presentMenu([.action("Item") { activations.append($0) }])
        defer { session.dismiss() }
        let row = try #require(root.menuView.rowScreenFrame(0))
        let point = NSPoint(x: row.midX, y: row.midY)
        if movesPointer {
            try sendMouse(.mouseMoved, at: point, to: root)
        }
        try sendMouse(.leftMouseDown, at: point, to: root)
        try sendMouse(.leftMouseUp, at: point, to: root)
        if !movesPointer {
            try #require(root.selection == 0)
            // Distinguish the second click from a delayed action triggered by the first.
            try sendMouse(.leftMouseDown, at: point, modifiers: .option, to: root)
            try sendMouse(.leftMouseUp, at: point, modifiers: .option, to: root)
        }
        try await waitForDismissal(session)
        #expect(activations == [movesPointer ? [] : .option])
    }

    @Test
    func quickClicksOpenOnlyTheLastHoveredSubmenu() async throws {
        let items: [AlternativeMenuItem] = ["First", "Second", "Third"].map { title in
            .submenu(title, menu: .init(items: [.action("\(title) child") { _ in }]))
        }
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }

        try hoverRow(0, in: root)
        try await waitForSubmenu(at: 0, in: root)
        let child = try #require(visibleSubmenu(of: root))
        #expect(child.items.first?.title == "First child")
        let originalItem = try #require(child.menuView.menuAccessibilityView.accessibilityChildren()?.first as? NSAccessibilityElement)

        for index in 1...2 {
            let row = try #require(root.menuView.rowScreenFrame(index))
            let point = NSPoint(x: row.midX, y: row.midY)
            for type in [NSEvent.EventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
                try sendMouse(type, at: point, to: root)
            }
            #expect(root.selection == index)
            #expect(root.menuView.expandedRow == nil)
        }

        try await waitForSubmenu(at: 2, in: root)
        #expect(child.isVisible)
        #expect(child.items.first?.title == "Third child")
        #expect(child.selection == nil)
        #expect(!originalItem.accessibilityPerformPress())
    }

    @Test(arguments: [false, true])
    func positionsLeadingSeparatorsWithoutMovingTheCustomHeader(hasHeader: Bool) throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let header = hasHeader ? AlternativeMenuHeader(height: 30, minimumWidth: 240) { EmptyView() } : nil
        let root = AlternativeMenuPanel(header: header)
        let session = AlternativeMenuSession(root: root)
        defer { session.dismiss() }
        let point = NSPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY)
        let item = AlternativeMenuItem.action("Item") { _ in }
        session.present(at: point, menu: .init(items: [item]))
        let originalFrame = root.frame

        session.present(at: point, menu: .init(items: [.separator, .separator, item, .separator]))

        #expect(root.frame == originalFrame.offsetBy(dx: 0, dy: hasHeader ? 0 : -AlternativeMenuStyle.current.padding))
    }

    @Test(arguments: [false, true])
    func treatsSeparatorOnlyMenusLikeEmptyMenusWhenPresentingAndUpdating(hasHeader: Bool) throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let header = hasHeader ? AlternativeMenuHeader(height: 30, minimumWidth: 240) { EmptyView() } : nil
        let root = AlternativeMenuPanel(header: header)
        var dismissals = 0
        let session = AlternativeMenuSession(root: root, onDismiss: { dismissals += 1 })
        defer { session.dismiss() }
        let point = NSPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY)
        let separators: [AlternativeMenuItem] = [.separator, .separator]

        session.present(at: point, menu: .init(items: separators))
        #expect(session.isVisible == hasHeader)
        #expect(dismissals == (hasHeader ? 0 : 1))
        session.dismiss()

        session.present(at: point, menu: .init(items: [.action("Item") { _ in }]))
        try #require(session.isVisible)
        dismissals = 0
        session.updateItems(separators)

        #expect(session.isVisible == hasHeader)
        #expect(dismissals == (hasHeader ? 0 : 1))
        #expect(root.selection == nil)
        #expect(root.menuView.menuAccessibilityView.accessibilityChildren()?.isEmpty == true)
    }

    @Test(arguments: [false, true], [false, true])
    func opensOnlySubmenusWithVisibleContents(hasChildItem: Bool, hasSeparators: Bool) throws {
        var children: [AlternativeMenuItem] = hasChildItem ? [.action("Child") { _ in }] : []
        if hasSeparators {
            children = [.separator] + children + [.separator, .separator]
        }
        let items: [AlternativeMenuItem] = [
            .separator,
            .submenu("Parent", menu: .init(items: children)),
            .separator
        ]
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }
        try #require(session.isVisible)
        let parent = try #require(root.menuView.menuAccessibilityView.accessibilityChildren()?.first as? NSAccessibilityElement)

        #expect(parent.accessibilityPerformPress())

        #expect(session.isVisible)
        #expect(root.selection == 1)
        #expect(root.menuView.expandedRow == (hasChildItem ? 1 : nil))
        #expect(parent.isAccessibilityExpanded() == hasChildItem)
        #expect(!root.menuView.isSelectionEmphasized)
    }
}

extension AlternativeMenuSessionTests {
    @Test
    func arrowNavigationWrapsOnlyOnFreshUnmodifiedPresses() throws {
        let items: [AlternativeMenuItem] = [
            .sectionHeader("Results"),
            .action("First") { _ in },
            .separator,
            .action("Last") { _ in },
            .action("Disabled", isEnabled: false) { _ in }
        ]
        let (session, root) = try presentMenu(items, highlightsFirstItem: true)
        defer { session.dismiss() }
        try #require(root.selection == 1)
        try #require(root.menuView.rowScreenFrame(1) != nil)

        func press(_ key: NSEvent.SpecialKey, modifiers: NSEvent.ModifierFlags = [], isARepeat: Bool = false) throws {
            let characters = String(key.unicodeScalar)
            let event = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
                windowNumber: root.windowNumber, context: nil,
                characters: characters, charactersIgnoringModifiers: characters,
                isARepeat: isARepeat, keyCode: key == .downArrow ? 125 : 126
            ))
            #expect(session.handleKey(event))
        }

        try press(.upArrow)
        #expect(root.selection == 1)
        try press(.upArrow, isARepeat: true)
        #expect(root.selection == 1)
        session.isVerticalArrowKeyNavigationLoopingEnabled = true
        try press(.upArrow)
        #expect(root.selection == 3)
        try press(.downArrow)
        #expect(root.selection == 1)

        try press(.downArrow, isARepeat: true)
        #expect(root.selection == 3)
        try press(.downArrow, isARepeat: true)
        #expect(root.selection == 3)
        try press(.upArrow, isARepeat: true)
        #expect(root.selection == 1)
        try press(.upArrow, isARepeat: true)
        #expect(root.selection == 1)
        try press(.upArrow)
        #expect(root.selection == 3)

        for modifiers in [NSEvent.ModifierFlags.shift, .control, [.shift, .control]] {
            try press(.downArrow, modifiers: modifiers)
            #expect(root.selection == 3)
            try press(.upArrow, modifiers: modifiers)
            #expect(root.selection == 1)
            try press(.downArrow, modifiers: modifiers)
            #expect(root.selection == 3)
        }

        session.isVerticalArrowKeyNavigationLoopingEnabled = false
        try press(.downArrow)
        #expect(root.selection == 3)
    }

    @Test
    func controlNavigationSkipsDisabledRowsBeforeMatchingShortcuts() throws {
        let (session, root) = try presentMenu([
            .action("First", keyEquivalent: "p", keyEquivalentModifierMask: .control) { _ in Issue.record("Unexpected shortcut") },
            .action("Disabled", isEnabled: false) { _ in },
            .action("Last", keyEquivalent: "n", keyEquivalentModifierMask: .control) { _ in Issue.record("Unexpected shortcut") }
        ])
        defer { session.dismiss() }
        session.isVerticalArrowKeyNavigationLoopingEnabled = true

        try sendControlKey("\u{e}", letter: "n", code: 45, to: root)
        #expect(root.selection == 0)
        try sendControlKey("\u{e}", letter: "n", code: 45, to: root)
        #expect(root.selection == 2)
        try sendControlKey("\u{e}", letter: "n", code: 45, to: root)
        #expect(root.selection == 2)
        try sendControlKey("\u{10}", letter: "p", code: 35, to: root)
        #expect(root.selection == 0)
        try sendControlKey("\u{16}", letter: "v", code: 9, to: root)
        #expect(root.selection == 2)
    }

    @Test
    func controlFAndBEnterAndLeaveTheSelectedSubmenu() throws {
        let (session, root) = try presentMenu([
            .submenu("Parent", menu: .init(items: [.action("Child") { _ in }]))
        ])
        defer { session.dismiss() }
        try sendKey(.downArrow, code: 125, to: root)
        try sendKey("\u{6}", code: 3, modifiers: .control, to: root)
        let child = try #require(visibleSubmenu(of: root))
        #expect(child.selection == 0)
        try sendKey("\u{2}", code: 11, modifiers: .control, to: root)
        #expect(!child.isVisible)
        #expect(root.selection == 0)
    }

    @Test
    func commandArrowsSkipDisabledGroupsAndTakePriorityOverShortcuts() throws {
        let (session, root) = try presentMenu([
            .action("First") { _ in },
            .sectionHeader("Heading"),
            .action("Shortcut", keyEquivalent: String(NSEvent.SpecialKey.downArrow.unicodeScalar)) { _ in
                Issue.record("Navigation must not activate the Command-Down shortcut")
            },
            .separator,
            .action("Disabled", isEnabled: false) { _ in },
            .separator,
            .action("Second") { _ in },
            .action("Last") { _ in }
        ])
        defer { session.dismiss() }

        for row in [0, 6, 7] {
            try sendKey(.downArrow, code: 125, modifiers: .command, to: root)
            #expect(root.selection == row)
        }
        try sendKey(.upArrow, code: 126, modifiers: .command, to: root)
        #expect(root.selection == 0)
    }

    @Test
    func commandArrowsRevealTheGroupBoundaryBeforeSkippingDisabledItems() throws {
        let screen = try MenuTestScreen()
        let line = AlternativeMenuStyle.current.minimumRowHeight
        let page = screen.rowsPerScreen
        var items = Array(repeating: AlternativeMenuItem.action("Item") { _ in }, count: page * 3)
        items[6] = .separator
        items[7] = .action("Disabled", isEnabled: false) { _ in }
        items[page * 2] = .separator
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }

        try sendKey(.end, code: 119, to: root)
        try sendKey(.upArrow, code: 126, modifiers: .command, to: root)
        #expect(root.selection == 8)
        #expect(root.menuView.rowScreenFrame(7)?.maxY == root.frame.maxY - line)

        try sendKey(.end, code: 119, to: root)
        let menu = root.menuView.menuAccessibilityView
        let first = try #require(menu.accessibilityChildren()?.first)
        menu.setAccessibilitySelectedChildren([first])
        try #require(root.menuView.rowScreenFrame(6) == nil)
        try sendKey(.downArrow, code: 125, modifiers: .command, to: root)
        #expect(root.selection == 8)
        #expect(root.menuView.rowScreenFrame(6)?.maxY == root.frame.maxY - line)
    }

    @Test(arguments: [false, true])
    func commandDownRevealsTheNextGroupAtTheBottom(skipsDisabledRow: Bool) throws {
        let screen = try MenuTestScreen()
        let line = AlternativeMenuStyle.current.minimumRowHeight
        let last = 2 * screen.rowsPerScreen - 1
        var items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: last + 1)
        items[last - 2] = skipsDisabledRow ? .action("Disabled", isEnabled: false) { _ in } : .separator
        if skipsDisabledRow { items[last - 3] = .separator }
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }
        try sendKey(.downArrow, code: 125, to: root)
        try sendKey(.downArrow, code: 125, modifiers: .command, to: root)
        #expect(root.selection == last - 1)
        #expect(root.menuView.rowScreenFrame(last - 1)?.minY == root.frame.minY + (skipsDisabledRow ? 0 : line))
        #expect(root.edgeScrollDirection(at: NSPoint(x: root.frame.midX, y: root.frame.minY + 8)) == 0)
    }

    @Test
    func arrowsRevealTheMenuEdgesAndSkipDisabledItems() throws {
        let screen = try MenuTestScreen()
        let line = AlternativeMenuStyle.current.minimumRowHeight
        let count = screen.rowsPerScreen + 10
        let (session, root) = try presentMenu((0..<count).map { index in
            .action("Item", isEnabled: (3..<(count - 3)).contains(index)) { _ in }
        })
        defer { session.dismiss() }

        try sendKey(.upArrow, code: 126, to: root)
        #expect(root.selection == count - 4)
        #expect(root.menuView.rowScreenFrame(count - 1)?.height == line)

        session.isVerticalArrowKeyNavigationLoopingEnabled = true
        try sendKey(.downArrow, code: 125, to: root)
        #expect(root.selection == 3)
        #expect(root.menuView.rowScreenFrame(0)?.height == line)

        session.isVerticalArrowKeyNavigationLoopingEnabled = false
        try sendKey(.downArrow, code: 125, modifiers: .option, to: root)
        #expect(root.selection == count - 4)
        #expect(root.menuView.rowScreenFrame(count - 1)?.height == line)
        try sendKey(.upArrow, code: 126, modifiers: .option, to: root)
        #expect(root.selection == 3)
        #expect(root.menuView.rowScreenFrame(0)?.height == line)
    }

    @Test(arguments: [false, true], [false, true])
    func arrowsRevealDisabledRowsBeyondTheSelection(down: Bool, scrollsSelectionOffscreen: Bool) throws {
        let screen = try MenuTestScreen()
        let line = AlternativeMenuStyle.current.minimumRowHeight
        let rowsPerScreen = screen.rowsPerScreen + 1
        let count = rowsPerScreen * 4
        let first = scrollsSelectionOffscreen ? rowsPerScreen : 3
        let last = count - 1 - first
        let (session, root) = try presentMenu((0..<count).map { index in
            .action("Item", isEnabled: index == first || index == last) { _ in }
        })
        defer { session.dismiss() }

        try sendVerticalArrow(down: down, to: root)
        try sendVerticalArrow(down: down, isARepeat: true, to: root)
        let current = down ? last : first
        try #require(root.selection == current)
        let row = try #require(root.menuView.rowScreenFrame(current))
        #expect(down ? row.minY == root.frame.minY + line : row.maxY == root.frame.maxY - line)

        try sendVerticalArrow(down: down, isARepeat: true, to: root)
        #expect(root.menuView.rowScreenFrame(down ? count - 1 : 0)?.height == line)
        #expect(root.selection == (scrollsSelectionOffscreen ? nil : current))

        // Once NSMenu clears the selection, the next repeat starts at the opposite edge.
        try sendVerticalArrow(down: down, isARepeat: true, to: root)
        let expected = scrollsSelectionOffscreen ? (down ? first : last) : current
        #expect(root.selection == expected)
        #expect(root.menuView.rowScreenFrame(expected)?.height == line)
    }

    @Test(arguments: [false, true], [false, true])
    func confirmingAfterMovingUpPastTheHiddenLastRow(growsUpward: Bool, isRepeat: Bool) async throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let last = 3 * screen.rowsPerScreen
        var performed = false
        var items = Array(repeating: AlternativeMenuItem.action("Disabled", isEnabled: false) { _ in }, count: last)
        // Place the first page's lower edge inside a row on any display.
        let extra = (screen.availableHeight - style.padding - 1).truncatingRemainder(dividingBy: style.minimumRowHeight)
        let image = NSImage(size: NSSize(width: 16, height: style.minimumRowHeight + extra - style.rowContentVerticalPadding))
        items[0] = .action("Disabled", isEnabled: false, image: image) { _ in }
        items.append(.action("Last") { _ in performed = true })
        let gap = growsUpward ? style.minimumRowHeight + 2 * style.padding + 1 : 0
        let (session, root) = try presentMenu(items, at: screen.anchor(gap: gap))
        defer { session.dismiss() }
        try #require(root.frame.maxY == screen.top - gap)
        try sendKey(.upArrow, code: 126, to: root)
        try #require(root.selection == last)
        try #require(root.menuView.rowScreenFrame(last) != nil)
        try sendKey(.upArrow, code: 126, isARepeat: isRepeat, to: root)
        try #require(root.selection == last)
        try #require(root.menuView.rowScreenFrame(last) == nil)
        try #require(root.menuView.rowScreenFrame(0) != nil)
        try sendKey(.upArrow, code: 126, isARepeat: isRepeat, to: root)
        #expect(root.selection == (growsUpward ? last : nil))
        #expect(root.menuView.rowScreenFrame(last) == nil)
        try sendKey("\r", code: 36, to: root)
        try await waitForDismissal(session)
        #expect(performed == growsUpward)
    }

    @Test(arguments: [false, true], [false, true])
    func arrowsPreserveOffscreenSelectionsFromTheOpeningPage(down: Bool, startsOnPage: Bool) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let height = screen.availableHeight
        // Place the second enabled row one point to either side of the page boundary.
        let distance = height - style.padding - (down ? line : 0) + (startsOnPage ? -1 : 1)
        let steps = Int(distance / line)
        let count = steps * 3
        let start = down ? 0 : count - 1
        let target = down ? steps : count - 1 - steps
        let imageHeight = line + distance.truncatingRemainder(dividingBy: line) - style.rowContentVerticalPadding
        let image = NSImage(size: NSSize(width: 16, height: imageHeight))
        let items = (0..<count).map { index in
            AlternativeMenuItem.action(
                "Row", isEnabled: index == start || index == target,
                image: index == (down ? target - 1 : target + 1) ? image : nil
            ) { _ in }
        }
        let root = AlternativeMenuPanel()
        let session = AlternativeMenuSession(root: root)
        defer { session.dismiss() }

        func checkSelection(gap: CGFloat, opensAbove: Bool = false, keepsSelection: Bool) throws {
            let anchorY = opensAbove ? screen.top - height + gap : screen.top - style.padding - gap
            let point = NSPoint(x: screen.midX, y: anchorY)
            session.present(at: point, menu: .init(items: items))
            try #require(root.frame.height == height - gap)
            try sendVerticalArrow(down: down, to: root)
            try sendVerticalArrow(down: down, isARepeat: true, to: root)
            try #require(root.selection == target)

            try sendVerticalArrow(down: down, isARepeat: true, to: root)
            #expect(root.menuView.rowScreenFrame(target) == nil)
            #expect(root.menuView.rowScreenFrame(down ? count - 1 : 0)?.height == line)
            #expect(root.selection == (keepsSelection ? target : nil))
            try sendVerticalArrow(down: down, isARepeat: true, to: root)
            #expect(root.selection == (keepsSelection ? target : start))
        }

        try checkSelection(gap: 0, keepsSelection: startsOnPage)
        let paddedRow = line + 2 * style.padding
        if !down {
            // Growing down from the top of the screen leaves the opening page intact.
            try checkSelection(gap: paddedRow + 1, opensAbove: true, keepsSelection: startsOnPage)
        }
        if startsOnPage {
            // A shorter opening page immediately affects Down. Up allows one
            // padded row of upward growth before it counts the arrow.
            if !down {
                try checkSelection(gap: paddedRow, keepsSelection: true)
            }
            try checkSelection(gap: down ? 1 : paddedRow + 1, keepsSelection: false)
        }
    }

    @Test(arguments: [false, true], [false, true])
    func reversingAcrossDisabledRowsUsesThePageWhereTheRowWasSelected(down: Bool, visitsNeighbor: Bool) throws {
        let page = try MenuTestScreen().rowsPerScreen + 1
        let count = page * (visitsNeighbor ? 4 : 2)
        let distance = visitsNeighbor ? page * 2 : page / 2
        let boundary = down ? distance : count - 1 - distance
        let (session, root) = try presentMenu((0..<count).map { index in
            .action("Row", isEnabled: down ? index <= boundary : index >= boundary) { _ in }
        })
        defer { session.dismiss() }

        func move(down: Bool) throws {
            try sendVerticalArrow(down: down, to: root)
        }

        try move(down: !down)
        if visitsNeighbor {
            // The same boundary row is already visible on the way back.
            try move(down: !down)
            try move(down: down)
        }
        try #require(root.selection == boundary)
        try move(down: down)
        #expect(root.menuView.rowScreenFrame(boundary) == nil)
        #expect(root.selection == (visitsNeighbor ? boundary : nil))
        try move(down: !down)
        let neighbor = boundary + (down ? -1 : 1)
        #expect(root.selection == (visitsNeighbor ? neighbor : boundary))
    }

    @Test
    func growingTheFirstPageKeepsTheSelectionWhenScrollingPastDisabledRows() throws {
        let screen = try #require(NSScreen.main)
        let page = Int(screen.visibleFrame.height / AlternativeMenuStyle.current.minimumRowHeight)
        let target = page * 3 / 4
        let (session, root) = try presentMenu((0..<(page * 3)).map { index in
            .action("Row", isEnabled: index == 0 || index == target) { _ in }
        })
        defer { session.dismiss() }
        try #require(root.menuView.rowScreenFrame(target) == nil)
        try sendKey(.downArrow, code: 125, to: root)
        try sendKey(.downArrow, code: 125, to: root)
        try #require(root.menuView.rowScreenFrame(0) != nil)
        try #require(root.menuView.rowScreenFrame(target) != nil)
        try sendKey(.downArrow, code: 125, to: root)
        #expect(root.menuView.rowScreenFrame(target) == nil)
        #expect(root.selection == target)
    }

    @Test(arguments: [false, true], [false, true])
    func scrollingPastDisabledItemsRequiresAnInitiallyVisibleAccessibilitySelection(down: Bool, revealsRow: Bool) throws {
        let screen = try MenuTestScreen()
        let line = AlternativeMenuStyle.current.minimumRowHeight
        let enabledCount = screen.rowsPerScreen + 20
        let disabledCount = 10
        let count = enabledCount + disabledCount
        let target = down ? enabledCount - 1 : disabledCount
        let (session, root) = try presentMenu((0..<count).map { index in
            .action("Row", isEnabled: down ? index <= target : index >= target) { _ in }
        })
        defer { session.dismiss() }
        if !down { root.moveToEdge(bottom: true) }
        let menu = root.menuView.menuAccessibilityView
        let row = try #require(menu.accessibilityChildren()?[target] as? NSAccessibilityElement)
        if revealsRow {
            row.setAccessibilitySelected(true)
        } else {
            menu.setAccessibilitySelectedChildren([row])
        }
        try #require(root.selection == target)
        try #require((root.menuView.rowScreenFrame(target) != nil) == revealsRow)

        root.moveSelection(by: down ? 1 : -1)
        #expect(root.menuView.rowScreenFrame(down ? count - 1 : 0)?.height == line)
        #expect(root.menuView.rowScreenFrame(target)?.height == line)
        #expect(root.selection == (revealsRow ? target : nil))
    }

    @Test(arguments: [false, true], [false, true])
    func downAtTheLastPageKeepsOnlyANearbyAccessibilitySelection(hasHeader: Bool, nearby: Bool) async throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let height = hasHeader ? 7 * line : 0
        let header = hasHeader ? AlternativeMenuHeader(height: height, minimumWidth: 240) { EmptyView() } : nil
        let root = AlternativeMenuPanel(header: header)
        let session = AlternativeMenuSession(root: root, mouseLocation: { .zero })
        defer { session.dismiss() }
        let target = screen.rowsPerScreen + 20
        let trailing = Int((screen.availableHeight - height - style.padding) / line) + (nearby ? 1 : 6)
        var performed: Int?
        let items = (0...target + trailing).map { index in
            AlternativeMenuItem.action("Row", isEnabled: index <= target) { _ in performed = index }
        }
        let anchor = NSPoint(x: screen.midX, y: screen.top - (hasHeader ? 0 : style.padding))
        session.present(at: anchor, menu: .init(items: items))
        let menu = root.menuView.menuAccessibilityView
        let rows = try #require(menu.accessibilityChildren() as? [NSAccessibilityElement])
        rows[target + trailing].setAccessibilitySelected(true)
        menu.setAccessibilitySelectedChildren([rows[target]])
        try #require(root.selection == target)
        let frame = try #require(root.menuView.rowScreenFrame(target, clippedToViewport: false))
        let distance = frame.minY - (root.frame.maxY - height)
        try #require(distance >= 0 && (distance <= line) == nearby)

        try sendKey(.downArrow, code: 125, to: root)
        #expect(root.selection == (nearby ? target : nil))
        try sendKey(.downArrow, code: 125, to: root)
        #expect(root.selection == (nearby ? target : 0))
        try sendKey(.carriageReturn, code: 36, to: root)
        try await waitForDismissal(session)
        #expect(performed == (nearby ? target : 0))
    }

    @Test
    func movingPastAnOffscreenAccessibilitySelectionAtTheTopClearsIt() throws {
        let first = try MenuTestScreen().rowsPerScreen + 1
        let (session, root) = try presentMenu((0..<(first + 2)).map { index in
            .action("Row", isEnabled: index >= first) { _ in }
        })
        defer { session.dismiss() }
        let menu = root.menuView.menuAccessibilityView
        let row = try #require(menu.accessibilityChildren()?[first] as? NSAccessibilityElement)
        menu.setAccessibilitySelectedChildren([row])
        try #require(root.selection == first)
        try #require(root.menuView.rowScreenFrame(first) == nil)

        try sendKey(.upArrow, code: 126, to: root)
        #expect(root.selection == nil)
        try sendKey(.downArrow, code: 125, to: root)
        #expect(root.selection == first)
    }

    @Test(arguments: [false, true])
    func loopingRequiresAFreshPressAfterScrollingPastDisabledRows(down: Bool) throws {
        let page = try MenuTestScreen().rowsPerScreen + 1
        let items = (0..<(page * 3)).map { index in
            AlternativeMenuItem.action("Row", isEnabled: index == page || index == page + 1) { _ in }
        }
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }
        session.isVerticalArrowKeyNavigationLoopingEnabled = true
        let boundary = down ? page + 1 : page
        try sendVerticalArrow(down: down, to: root)
        try sendVerticalArrow(down: down, isARepeat: true, to: root)
        try #require(root.selection == boundary)

        for _ in 0..<3 {
            try sendVerticalArrow(down: down, isARepeat: true, to: root)
            #expect(root.selection == boundary)
        }
        #expect(root.menuView.rowScreenFrame(down ? items.count - 1 : 0) != nil)
        try sendVerticalArrow(down: down, to: root)
        #expect(root.selection == (down ? page : page + 1))
    }

    @Test
    func navigationScrollsWithoutSelectingDisabledItems() throws {
        let screen = try MenuTestScreen()
        let line = AlternativeMenuStyle.current.minimumRowHeight
        let count = screen.rowsPerScreen + 10
        let item = AlternativeMenuItem.action("Disabled", isEnabled: false) { _ in
            Issue.record("A disabled action must not run")
        }
        let (session, root) = try presentMenu(Array(repeating: item, count: count))
        defer { session.dismiss() }

        for (key, code, modifiers, edge) in [
            (NSEvent.SpecialKey.downArrow, UInt16(125), NSEvent.ModifierFlags(), count - 1),
            (.upArrow, 126, [], 0),
            (.home, 115, [], count - 1),
            (.end, 119, [], 0),
            (.pageUp, 116, [], count - 1),
            (.pageDown, 121, [], 0),
            (.upArrow, 126, .option, count - 1),
            (.downArrow, 125, .option, 0)
        ] {
            try sendKey(key, code: code, modifiers: modifiers, to: root)
            #expect(root.selection == nil)
            #expect(root.menuView.rowScreenFrame(edge)?.height == line)
        }
    }

    @Test(arguments: [false, true])
    func pagingToAnAllDisabledEdgeRevealsTheNearestEnabledRow(down: Bool) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let count = Int(1.5 * screen.availableHeight / style.minimumRowHeight)
        let target = down ? count / 6 : count - 1 - count / 6
        let items = (0..<count).map { index in
            AlternativeMenuItem.action("Row", isEnabled: down ? index <= target : index >= target) { _ in }
        }
        let root = AlternativeMenuPanel()
        let session = AlternativeMenuSession(root: root)
        defer { session.dismiss() }
        let point = screen.anchor()
        session.present(at: point, menu: .init(items: items))

        try sendKey(down ? .pageDown : .pageUp, code: down ? 121 : 116, to: root)
        #expect(root.selection == target)
        #expect(root.menuView.rowScreenFrame(target)?.height == style.minimumRowHeight)
        try sendVerticalArrow(down: !down, to: root)
        #expect(root.selection == target + (down ? -1 : 1))
    }

    @Test(arguments: [false, true], [CGFloat(-1), 0, 1])
    func submenuAfterGrowingUpUsesThePreviousViewport(down: Bool, overlap: CGFloat) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let height = screen.availableHeight
        let count = Int(height / line) + 10
        let parent = count / 2
        let edge = down ? CGFloat(parent + 1) * line : height - 2 * style.padding - CGFloat(count - parent) * line
        var items = Array(repeating: AlternativeMenuItem.action("Row", isEnabled: false) { _ in }, count: count)
        items[parent] = .submenu("Parent", menu: .init(items: [.action("Child") { _ in }]))
        let (session, root) = try presentMenu(items, at: NSPoint(x: screen.midX, y: screen.bottom + edge + overlap))
        defer { session.dismiss() }
        let originalHeight = root.frame.height
        try sendVerticalArrow(down: down, to: root)
        try #require(root.selection == parent)
        try #require(root.frame.height > originalHeight)
        let row = try #require(root.menuView.rowScreenFrame(parent))
        #expect(root.frame.maxY - row.maxY == originalHeight - overlap - (down ? line : 0))
        try sendSubmenuArrow(opening: true, to: root)
        let child = try #require(visibleSubmenu(of: root))
        #expect((child.frame.minX == -style.padding) == (overlap <= 0))
    }

    @Test(arguments: [false, true], [CGFloat(-1), 0, 1])
    func scrollingPastDisabledRowsCanHideTheSubmenuAnchor(down: Bool, clearance: CGFloat) async throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let length = screen.availableHeight - style.padding - (down ? line : 2 * line) - clearance
        let count = Int(length / line) - 1
        let image = NSImage(size: NSSize(width: 16, height: length - CGFloat(count) * line - style.rowContentVerticalPadding))
        let disabled = AlternativeMenuItem.action("Row", isEnabled: false) { _ in }
        var longSide = Array(repeating: disabled, count: count)
        longSide.append(.action("Tall", isEnabled: false, image: image) { _ in })
        let shortSide = Array(repeating: disabled, count: 10)
        var items = down ? shortSide : longSide
        let parent = items.count
        items.append(.submenu("Parent", menu: .init(items: [.action("Child") { _ in }])))
        items += down ? longSide : shortSide
        let (session, root) = try presentMenu(items, at: screen.anchor())
        defer { session.dismiss() }
        try sendVerticalArrow(down: down, to: root)
        try sendVerticalArrow(down: down, to: root)
        let row = try #require(root.menuView.rowScreenFrame(parent, clippedToViewport: false))
        let edge = down ? root.frame.maxY - line : root.frame.minY + line
        try #require(row.minY == edge + (down ? -clearance : clearance))
        try await waitForSubmenu(at: parent, in: root)
        let child = try #require(visibleSubmenu(of: root))
        #expect((child.frame.minX == -style.padding) == (clearance <= 0))
    }

    @Test(arguments: [false, true], [false, true])
    func scrollingDuringThePreviewDelayKeepsTheOriginalAnchor(down: Bool, entersChild: Bool) async throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let count = Int(screen.availableHeight / style.minimumRowHeight) + 8
        let parent = count / 2
        var items = Array(repeating: AlternativeMenuItem.action("Row", isEnabled: false) { _ in }, count: count)
        items[parent] = .submenu("Parent", menu: .init(items: [.action("Child") { _ in }]))
        let (session, root) = try presentMenu(items, at: screen.anchor())
        defer { session.dismiss() }
        try sendVerticalArrow(down: down, to: root)
        let original = try #require(root.menuView.rowScreenFrame(parent))
        try sendVerticalArrow(down: down, to: root)
        let current = try #require(root.menuView.rowScreenFrame(parent))
        try #require(original != current)
        try #require(visibleSubmenu(of: root) == nil)
        if entersChild {
            try sendSubmenuArrow(opening: true, to: root)
        }
        try await waitForSubmenu(at: parent, in: root)
        let child = try #require(visibleSubmenu(of: root))
        let anchor = entersChild ? current : original
        #expect(child.frame.maxY == anchor.maxY + style.padding)
        #expect(child.selection == (entersChild ? 0 : nil))
    }

    @Test(arguments: [CGFloat(0), 1, 23, 24, 25, 36, 47, 48])
    func submenuUsesTheParentRowBehindTheUpArrow(distanceFromTop: CGFloat) throws {
        let screen = try MenuTestScreen()
        let style = AlternativeMenuStyle.current
        let line = style.minimumRowHeight
        let height = screen.availableHeight
        let parent = Int(height / line) + 2
        let tail = height - style.padding - distanceFromTop
        let count = Int(tail / line) - 1
        let imageHeight = tail - CGFloat(count) * line - style.rowContentVerticalPadding
        let image = NSImage(size: NSSize(width: 16, height: imageHeight))
        let item = AlternativeMenuItem.action("Row") { _ in }
        var items = Array(repeating: item, count: parent)
        items.append(.submenu("Parent", menu: .init(items: [item])))
        items += Array(repeating: item, count: count)
        items.append(.action("Last", image: image) { _ in })
        let (session, root) = try presentMenu(items, at: screen.anchor())
        defer { session.dismiss() }
        try sendKey(.end, code: 119, to: root)
        let menu = root.menuView.menuAccessibilityView
        let rows = try #require(menu.accessibilityChildren() as? [NSAccessibilityElement])
        menu.setAccessibilitySelectedChildren([rows[parent]])
        let frame = rows[parent].accessibilityFrame()
        try #require(frame.minY == screen.top - distanceFromTop)
        try sendSubmenuArrow(opening: true, to: root)
        let child = try #require(visibleSubmenu(of: root))
        if distanceFromTop == 0 {
            let primary = try #require(NSScreen.screens.first)
            #expect(child.frame.minX == -style.padding)
            #expect(child.frame.minY == primary.visibleFrame.minY + style.screenEdgeInset)
            return
        }
        #expect(child.frame.maxY == min(screen.top, frame.maxY + style.padding))
        if root.isRightToLeft {
            #expect(child.frame.maxX == root.frame.minX + style.padding)
        } else {
            #expect(child.frame.minX == root.frame.maxX - style.padding)
        }
    }

    @Test(arguments: [false, true], [(false, false), (false, true), (true, false), (true, true)])
    func scrollingPastDisabledRowsKeepsTheSubmenuPreview(
        down: Bool, preview: (startsAtEdge: Bool, waitsForPreview: Bool)
    ) async throws {
        let (startsAtEdge, waitsForPreview) = preview
        let style = AlternativeMenuStyle.current
        var items = try threePagesOfDisabledRows()
        let parent = startsAtEdge ? (down ? 0 : items.count - 1) : items.count / 2
        items[parent] = .submenu("Parent", menu: .init(items: [.action("Child") { _ in }]))
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }
        try sendVerticalArrow(down: down, to: root)
        try #require(root.menuView.rowScreenFrame(parent) != nil)
        if waitsForPreview {
            try await waitForSubmenu(at: parent, in: root)
        }
        let originalFrame = visibleSubmenu(of: root)?.frame
        try #require((originalFrame != nil) == waitsForPreview)

        try sendVerticalArrow(down: down, to: root)
        #expect(root.selection == (startsAtEdge || !waitsForPreview ? parent : nil))
        try #require(root.menuView.rowScreenFrame(parent) == nil)
        try await waitForSubmenu(at: parent, in: root)
        #expect(root.selection == (startsAtEdge ? parent : nil))
        let child = try #require(visibleSubmenu(of: root))
        #expect(child.selection == nil)
        if let originalFrame {
            #expect(child.frame == originalFrame)
        } else {
            let primary = try #require(NSScreen.screens.first)
            #expect(child.frame.minX == -style.padding)
            #expect(child.frame.minY == primary.visibleFrame.minY + style.screenEdgeInset)
        }
        try sendSubmenuArrow(opening: true, to: root)
        #expect(child.isVisible)
        #expect(child.selection == (startsAtEdge ? 0 : nil))
    }

    @Test(arguments: [false, true], [false, true])
    func enteringAnOffscreenParentBeforeItsPreviewSelectsTheFirstEnabledChild(down: Bool, usesReturn: Bool) async throws {
        let disabled = AlternativeMenuItem.action("Disabled", isEnabled: false) { _ in }
        var performed = false
        let child = AlternativeMenu(items: [disabled, .action("Child") { _ in performed = true }])
        var items = try threePagesOfDisabledRows()
        let parent = items.count / 3
        items[parent] = .submenu("Parent", menu: child)
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }
        try sendVerticalArrow(down: down, to: root)
        try sendVerticalArrow(down: down, to: root)
        try #require(root.menuView.rowScreenFrame(parent) == nil)
        try #require(visibleSubmenu(of: root) == nil)

        if usesReturn {
            try sendKey("\r", code: 36, to: root)
        } else {
            try sendSubmenuArrow(opening: true, to: root)
        }
        #expect(root.selection == nil)
        #expect(visibleSubmenu(of: root)?.selection == 1)
        try sendKey("\r", code: 36, to: root)
        try await waitForDismissal(session)
        #expect(performed)
    }

    @Test(arguments: [false, true])
    func repeatedArrowsWhileWaitingForAPreviewDoNotActivateTheOppositeEdge(down: Bool) async throws {
        var items = try threePagesOfDisabledRows()
        let parent = items.count / 2
        let edge = down ? 0 : items.count - 1
        var performed = false
        items[edge] = .action("Edge") { _ in performed = true }
        items[parent] = .submenu("Parent", menu: .init(items: [.action("Child") { _ in performed = true }]))
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }
        try sendVerticalArrow(down: down, to: root)
        try #require(root.selection == edge)
        try sendVerticalArrow(down: down, isARepeat: true, to: root)
        try #require(root.selection == parent)
        for _ in 0..<2 {
            try sendVerticalArrow(down: down, isARepeat: true, to: root)
            #expect(root.selection == parent)
            #expect(root.menuView.rowScreenFrame(parent) == nil)
        }
        try await waitForSubmenu(at: parent, in: root)
        #expect(root.selection == nil)
        try sendKey("\r", code: 36, to: root)
        try await waitForDismissal(session)
        #expect(!performed)
    }

    @Test(arguments: [false, true], [false, true])
    func returningToAnEdgeAfterTheParentSelectionClearsKeepsItsPreview(down: Bool, waitsForPreview: Bool) async throws {
        var items = try threePagesOfDisabledRows()
        let parent = items.count / 2
        let edge = down ? 0 : items.count - 1
        var performed: [String] = []
        items[edge] = .action("Edge") { _ in performed.append("Edge") }
        items[parent] = .submenu("Parent", menu: .init(items: [.action("Child") { _ in performed.append("Child") }]))
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }
        try sendVerticalArrow(down: down, to: root)
        try #require(root.selection == edge)
        try sendVerticalArrow(down: down, to: root)
        try #require(root.selection == parent)
        if waitsForPreview { try await waitForSubmenu(at: parent, in: root) }
        try #require((visibleSubmenu(of: root) != nil) == waitsForPreview)
        try sendVerticalArrow(down: down, to: root)
        try await waitForSubmenu(at: parent, in: root)
        try #require(root.selection == nil)
        let child = try #require(visibleSubmenu(of: root))
        let frame = child.frame

        try sendVerticalArrow(down: down, to: root)
        #expect(root.selection == edge)
        #expect(root.menuView.rowScreenFrame(parent) == nil)
        #expect(visibleSubmenu(of: root) === child)
        #expect(root.menuView.expandedRow == parent)
        #expect(child.frame == frame)
        #expect(child.selection == nil)
        try sendVerticalArrow(down: !down, isARepeat: true, to: root)
        #expect(visibleSubmenu(of: root) === child)
        try sendKey("\r", code: 36, to: root)
        try await waitForDismissal(session)
        #expect(performed == ["Edge"])
    }

    @Test(arguments: [false, true], [(true, false), (false, true), (false, false)])
    func movingBetweenDistantRowsKeepsOnlyAnOffscreenPreview(down: Bool, nearby: (before: Bool, after: Bool)) async throws {
        var items = try threePagesOfDisabledRows()
        let edge = down ? 0 : items.count - 1
        let direction = down ? 1 : -1
        let parent = nearby.before ? edge + direction : items.count / 2
        let target = nearby.after ? parent + direction : items.count - 1 - edge
        items[edge] = .action("Start") { _ in }
        items[parent] = .submenu("Parent", menu: .init(items: [.action("Child") { _ in }]))
        items[target] = .action("Target") { _ in }
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }
        try sendVerticalArrow(down: down, to: root)
        try #require(root.selection == edge)
        try sendVerticalArrow(down: down, to: root)
        try await waitForSubmenu(at: parent, in: root)
        let child = try #require(visibleSubmenu(of: root))
        let frame = child.frame
        try sendVerticalArrow(down: down, to: root)
        #expect(root.selection == target)
        #expect((root.menuView.rowScreenFrame(parent) != nil) == nearby.after)
        // Only a parent on neither the starting nor the destination page
        // leaves a preview behind when the selection moves to a sibling.
        if nearby.before || nearby.after {
            #expect(visibleSubmenu(of: root) == nil)
            #expect(root.menuView.expandedRow == nil)
        } else {
            #expect(visibleSubmenu(of: root) === child)
            #expect(child.frame == frame)
            #expect(root.menuView.expandedRow == parent)
        }
    }

    @Test(arguments: [false, true], [(false, false), (true, false), (false, true), (true, true)])
    func reselectingThePreviewedParentRestartsItsDelay(down: Bool, move: (waits: Bool, pastParent: Bool)) async throws {
        var items = try threePagesOfDisabledRows()
        let parent = items.count / 2
        let edge = down ? 0 : items.count - 1
        items[edge] = .submenu("Edge", menu: .init(items: [.action("Other child") { _ in }]))
        items[parent] = .submenu("Parent", menu: .init(items: [.action("Child") { _ in }]))
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }
        for _ in 0..<2 {
            try sendVerticalArrow(down: down, to: root)
        }
        try await waitForSubmenu(at: parent, in: root)
        let child = try #require(visibleSubmenu(of: root))
        let frame = child.frame
        try sendVerticalArrow(down: down, to: root)
        try #require(root.selection == nil)

        try sendVerticalArrow(down: !down, to: root)
        try #require(root.selection == parent)
        try #require(visibleSubmenu(of: root) === child)
        if move.waits { try await Task.sleep(for: .milliseconds(350)) }
        #expect(child.frame == frame)
        if move.pastParent {
            try sendVerticalArrow(down: down, to: root)
            #expect(root.selection == (move.waits ? nil : parent))
            if !move.waits { try await Task.sleep(for: .milliseconds(350)) }
            #expect(root.selection == nil)
            #expect(visibleSubmenu(of: root) === child)
            #expect(child.frame == frame)
            return
        }
        try sendVerticalArrow(down: !down, to: root)
        #expect(root.selection == edge)
        #expect(root.menuView.expandedRow == (move.waits ? parent : nil))
        #expect(child.isVisible == move.waits)
        try await waitForSubmenu(at: edge, in: root)
        #expect(visibleSubmenu(of: root)?.items.first?.title == "Other child")
    }

    @Test(arguments: [false, true])
    func reselectingAPendingOffscreenParentStartsAFreshSelection(byTitle: Bool) async throws {
        var items = try threePagesOfDisabledRows()
        let parent = items.count / 3
        items[parent] = .submenu("Parent", menu: .init(items: [.action("Child") { _ in }]))
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }
        try sendKey(.upArrow, code: 126, to: root)
        try sendKey(.upArrow, code: 126, to: root)
        try #require(root.menuView.rowScreenFrame(parent) == nil)
        try #require(visibleSubmenu(of: root) == nil)
        if byTitle {
            try sendKey("p", code: 35, to: root)
            #expect(visibleSubmenu(of: root) == nil)
        } else {
            try sendKey(.end, code: 119, to: root)
            try await waitForSubmenu(at: parent, in: root)
            let child = try #require(visibleSubmenu(of: root))
            #expect(child.frame.minX != -AlternativeMenuStyle.current.padding)
        }
        #expect(root.selection == parent)
        #expect(root.menuView.rowScreenFrame(parent) != nil)
    }

    @Test(arguments: [false, true])
    func commandArrowsStartAtThePendingOffscreenParent(down: Bool) throws {
        var items = try threePagesOfDisabledRows()
        let parent = items.count / 2
        items[items.count - 1] = .action("Last") { _ in }
        items[parent] = .submenu("Parent", menu: .init(items: [.action("Child") { _ in }]))
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }
        for _ in 0..<3 { try sendKey(.upArrow, code: 126, to: root) }
        try #require(root.selection == parent)
        try #require(root.menuView.rowScreenFrame(parent) == nil)
        try #require(visibleSubmenu(of: root) == nil)
        try sendVerticalArrow(down: down, modifiers: .command, to: root)
        let target = down ? items.count - 1 : parent
        #expect(root.selection == target)
        #expect(root.menuView.rowScreenFrame(target) != nil)
    }

    @Test(arguments: [1, 2], [false, true])
    func enteringASubmenuSkipsDisabledRowsBeforeRevealingTheFirstItem(trailing: Int, waitsForPreview: Bool) async throws {
        let screen = try MenuTestScreen()
        let line = AlternativeMenuStyle.current.minimumRowHeight
        let first = screen.rowsPerScreen + 20
        let rows = (0...(first + trailing)).map { AlternativeMenuItem.action("Row", isEnabled: $0 >= first) { _ in } }
        let (session, root) = try presentMenu([.submenu("Parent", menu: .init(items: rows))])
        defer { session.dismiss() }
        try sendKey(.downArrow, code: 125, to: root)
        if waitsForPreview { try await waitForSubmenu(at: 0, in: root) }
        try #require((visibleSubmenu(of: root) != nil) == waitsForPreview)
        try sendSubmenuArrow(opening: true, to: root)
        let child = try #require(visibleSubmenu(of: root))
        try #require(child.selection == first)
        let row = try #require(child.menuView.rowScreenFrame(first, clippedToViewport: false))
        #expect(row.minY == child.frame.minY + (trailing == 1 ? 0 : line))
        try sendKey(.downArrow, code: 125, to: root)
        #expect(child.selection == first + 1)
    }

    @Test
    func enteringAnEntirelyDisabledSubmenuReachesTheLastPage() throws {
        let count = try MenuTestScreen().rowsPerScreen + 20
        let rows = Array(repeating: AlternativeMenuItem.action("Disabled", isEnabled: false) { _ in }, count: count)
        let (session, root) = try presentMenu([.submenu("Parent", menu: .init(items: rows))])
        defer { session.dismiss() }
        try sendKey(.downArrow, code: 125, to: root)
        try sendSubmenuArrow(opening: true, to: root)
        let child = try #require(visibleSubmenu(of: root))
        #expect(child.selection == nil)
        #expect(child.menuView.rowScreenFrame(count - 1) != nil)
        try sendKey(.upArrow, code: 126, to: root)
        #expect(child.menuView.rowScreenFrame(0) != nil)
    }

    @Test(arguments: [false, true])
    func movingUpFromAnInitiallyHiddenSubmenuItemClearsTheSelection(waitsForPreview: Bool) async throws {
        let last = try MenuTestScreen().rowsPerScreen + 20
        let rows = (0...last).map { AlternativeMenuItem.action("Row", isEnabled: $0 == last) { _ in } }
        let (session, root) = try presentMenu([.submenu("Parent", menu: .init(items: rows))])
        defer { session.dismiss() }
        try sendKey(.downArrow, code: 125, to: root)
        if waitsForPreview { try await waitForSubmenu(at: 0, in: root) }
        try sendSubmenuArrow(opening: true, to: root)
        let child = try #require(visibleSubmenu(of: root))
        try #require(child.selection == last)
        try sendKey(.upArrow, code: 126, to: root)
        #expect(child.menuView.rowScreenFrame(last) == nil)
        #expect(child.selection == nil)
        try sendKey(.downArrow, code: 125, to: root)
        #expect(child.selection == last)
        #expect(child.menuView.rowScreenFrame(last) != nil)
    }

    @Test(arguments: [false, true])
    func arrowNavigationPreviewsSubmenusAtTheCurrentLevel(highlightsFirstItem: Bool) async throws {
        let items: [AlternativeMenuItem] = [
            .submenu("First", menu: .init(items: [.action("First child") { _ in }])),
            .separator,
            .submenu("Disabled", menu: .init(items: []), isEnabled: false),
            .submenu("Second", menu: .init(items: [
                .submenu("Second child", menu: .init(items: [.action("First grandchild") { _ in }])),
                .submenu("Nested", menu: .init(items: [.action("Grandchild") { _ in }]))
            ])),
            .action("Last") { _ in }
        ]
        let (session, root) = try presentMenu(items, highlightsFirstItem: highlightsFirstItem)
        defer { session.dismiss() }
        try #require(root.isKeyWindow)
        if !highlightsFirstItem {
            #expect(root.selection == nil)
            #expect(root.menuView.expandedRow == nil)
            try sendKey(.downArrow, code: 125, to: root)
            let firstRow = try #require(root.menuView.rowScreenFrame(0))
            let point = NSPoint(x: firstRow.midX, y: firstRow.midY)
            try sendMouse(.mouseMoved, at: point, to: root)
            try sendMouse(.leftMouseDown, at: point, to: root)
            try sendMouse(.leftMouseUp, at: point, to: root)
            try #require(root.menuView.expandedRow == nil)

            // Keep switching input on this row faster than the submenu delay.
            var offset: CGFloat = 1
            let deadline = ContinuousClock.now + .seconds(2)
            while root.menuView.expandedRow == nil, .now < deadline {
                try sendKey(.upArrow, code: 126, to: root)
                try sendMouse(.mouseMoved, at: NSPoint(x: point.x + offset, y: point.y), to: root)
                offset.negate()
                try await Task.sleep(for: .milliseconds(40))
            }
            try #require(root.menuView.expandedRow == 0)
        } else {
            try await waitForSubmenu(at: 0, in: root)
        }
        #expect(root.selection == 0)
        #expect(root.menuView.isSelectionEmphasized)

        try sendKey(.downArrow, code: 125, to: root)
        #expect(root.selection == 3)
        #expect(root.menuView.expandedRow == nil)
        try await waitForSubmenu(at: 3, in: root)
        let child = try #require(visibleSubmenu(of: root))
        #expect(child.items.first?.title == "Second child")
        #expect(child.selection == nil)
        #expect(child.menuView.expandedRow == nil)
        if highlightsFirstItem {
            try sendKey(.carriageReturn, code: 36, to: root)
        } else {
            try sendSubmenuArrow(opening: true, to: root)
        }
        #expect(child.selection == 0)
        try await waitForSubmenu(at: 0, in: child)
        #expect(child.menuView.isSelectionEmphasized)
        try sendKey(.downArrow, code: 125, to: root)
        #expect(child.selection == 1)
        try await waitForSubmenu(at: 1, in: child)
        try sendKey(.upArrow, code: 126, to: root)
        #expect(child.selection == 0)
        #expect(child.menuView.expandedRow == nil)

        try sendSubmenuArrow(opening: false, to: root)
        #expect(root.selection == 3)
        try sendKey(.downArrow, code: 125, to: root)
        #expect(root.selection == 4)
        #expect(root.menuView.expandedRow == nil)
        try sendKey(.upArrow, code: 126, to: root)
        #expect(root.selection == 3)
        try await waitForSubmenu(at: 3, in: root)
        try sendKey(.end, code: 119, to: root)
        #expect(root.selection == 4)
        #expect(root.menuView.expandedRow == nil)

        session.updateItems(items, highlightsFirstItem: false)
        #expect(root.menuView.expandedRow == nil)
        session.updateItems(items, highlightsFirstItem: true)
        try await waitForSubmenu(at: 0, in: root)
    }

    @Test(arguments: [
        (String(NSEvent.SpecialKey.downArrow.unicodeScalar), 125),
        ("s", 1),
        (String(NSEvent.SpecialKey.rightArrow.unicodeScalar), 124)
    ] as [(String, UInt16)], [false, true])
    func clickingAfterMenuKeyInputRequiresPointerMovementToActivate(key: (String, UInt16), movesPointer: Bool) async throws {
        let (characters, code) = key
        let expectedSelection = characters == String(NSEvent.SpecialKey.rightArrow.unicodeScalar) ? 0 : 1
        var actions: [String] = []
        let (session, root) = try presentMenu([
            .action("First") { _ in actions.append("First") },
            .action("Second") { _ in actions.append("Second") }
        ])
        defer { session.dismiss() }
        try hoverRow(0, in: root)
        try sendKey(characters, code: code, to: root)
        try #require(root.selection == expectedSelection)

        let row = try #require(root.menuView.rowScreenFrame(0))
        let point = NSPoint(x: row.midX + (movesPointer ? 1 : 0), y: row.midY)
        if movesPointer {
            try sendMouse(.mouseMoved, at: point, to: root)
        }
        try sendMouse(.leftMouseDown, at: point, to: root)
        try sendMouse(.leftMouseUp, at: point, to: root)
        try await waitForDismissal(session)
        #expect(actions == (movesPointer ? ["First"] : []))
    }

    @Test
    func releasingAfterArrowNavigationKeepsTheKeyboardSelection() async throws {
        var actions: [String] = []
        let (session, root) = try presentMenu([
            .action("First") { _ in actions.append("First") },
            .action("Second") { _ in actions.append("Second") }
        ])
        defer { session.dismiss() }
        try hoverRow(0, in: root)
        let row = try #require(root.menuView.rowScreenFrame(0))
        let point = NSPoint(x: row.midX, y: row.midY)
        try sendMouse(.leftMouseDown, at: point, to: root)
        try sendKey(.downArrow, code: 125, to: root)
        try #require(root.selection == 1)
        try sendMouse(.leftMouseUp, at: point, to: root)
        #expect(root.selection == 1)
        try sendKey(.carriageReturn, code: 36, to: root)
        try await waitForDismissal(session)
        #expect(actions == ["Second"])
    }

    @Test(arguments: [false, true], [false, true])
    func shortcutRevealsItsTargetUnlessAlreadySelectedAndVisible(alreadySelected: Bool, offscreen: Bool) async throws {
        let screen = try MenuTestScreen()
        let line = AlternativeMenuStyle.current.minimumRowHeight
        let index = Int(screen.availableHeight / line) + (offscreen ? 5 : -5)
        let image = NSImage(size: NSSize(width: 20, height: 10 * line))
        var performed = false
        var items = Array(repeating: AlternativeMenuItem.action("Item") { _ in }, count: index + 15)
        items[index] = .action("Preview", keyEquivalent: "j", image: image) { _ in performed = true }
        let root = AlternativeMenuPanel()
        let session = AlternativeMenuSession(root: root)
        defer { session.dismiss() }
        let anchor = NSPoint(x: screen.midX, y: screen.top)
        session.present(at: anchor, menu: .init(items: items))

        let visible = root.menuView.rowScreenFrame(index)
        let full = try #require(root.menuView.rowScreenFrame(index, clippedToViewport: false))
        try #require((visible == nil) == offscreen)
        try #require((visible?.height ?? 0) < full.height)
        if alreadySelected {
            if offscreen {
                let menu = root.menuView.menuAccessibilityView
                let rows = try #require(menu.accessibilityChildren())
                menu.setAccessibilitySelectedChildren([rows[index]])
            } else {
                try hoverRow(index, in: root)
            }
        }
        try #require(root.selection == (alreadySelected ? index : nil))
        try sendKey("j", code: 38, modifiers: .command, to: root)
        #expect(root.selection == index)
        if alreadySelected && !offscreen {
            #expect(root.menuView.rowScreenFrame(index) == visible)
        } else {
            #expect(root.menuView.rowScreenFrame(index)?.height == full.height)
        }
        try await waitForDismissal(session)
        #expect(performed)
    }

    struct ConfirmationKey {
        let character: String
        let code: UInt16
        var controlLetter: String?

        static let plain: [Self] = [
            .init(character: "\r", code: 36),
            .init(character: "\u{3}", code: 76),
            .init(character: " ", code: 49)
        ]
    }

    @Test(arguments: ConfirmationKey.plain + [nil], [false, true])
    func confirmingAnOffscreenSelectionOnlyRevealsItForAnAccessibilityPress(key: ConfirmationKey?, submenu: Bool) async throws {
        let index = try MenuTestScreen().rowsPerScreen + 1
        var performed = false
        var items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: index)
        items.append(submenu
            ? .submenu("Parent", menu: .init(items: [.action("Child") { _ in }]))
            : .action("Action") { _ in performed = true })
        let (session, root) = try presentMenu(items)
        defer { session.dismiss() }
        let menu = root.menuView.menuAccessibilityView
        let target = try #require(menu.accessibilityChildren()?.last as? NSAccessibilityElement)
        menu.setAccessibilitySelectedChildren([target])
        try #require(root.selection == index)
        try #require(root.menuView.rowScreenFrame(index) == nil)
        let initialFrame = target.accessibilityFrame()

        if let key {
            try sendKey(key.character, code: key.code, to: root)
            #expect(target.accessibilityFrame() == initialFrame)
            #expect(root.menuView.rowScreenFrame(index) == nil)
        } else {
            #expect(target.accessibilityPerformPress())
            #expect(root.menuView.rowScreenFrame(index) != nil)
        }
        if submenu {
            #expect(visibleSubmenu(of: root)?.selection == 0)
        } else {
            try await waitForDismissal(session)
            #expect(performed)
        }
    }

    @Test(arguments: ConfirmationKey.plain + [
        .init(character: "\u{3}", code: 8, controlLetter: "c"),
        .init(character: "\r", code: 46, controlLetter: "m")
    ], [false, true])
    func explicitShortcutWinsOverConfirmingTheSelection(key: ConfirmationKey, hasShortcut: Bool) async throws {
        let equivalent = key.controlLetter ?? key.character
        let modifiers: NSEvent.ModifierFlags = key.controlLetter == nil ? [] : .control
        var actions: [String] = []
        let (session, root) = try presentMenu([
            .action("Selected") { _ in actions.append("Selected") },
            .action("Shortcut", keyEquivalent: hasShortcut ? equivalent : "", keyEquivalentModifierMask: modifiers) { _ in
                actions.append("Shortcut")
            }
        ])
        defer { session.dismiss() }
        try sendKey(.downArrow, code: 125, to: root)
        try #require(root.selection == 0)
        try sendKey(key.character, code: key.code, modifiers: modifiers, ignoringModifiers: equivalent, to: root)
        try await waitForDismissal(session)
        #expect(actions == [hasShortcut ? "Shortcut" : "Selected"])
    }

    @Test(arguments: ConfirmationKey.plain)
    func confirmingWithoutASelectionDismissesTheMenu(key: ConfirmationKey) async throws {
        var performed = false
        let (session, root) = try presentMenu([.action("Item") { _ in performed = true }])
        defer { session.dismiss() }
        try #require(root.selection == nil)
        try sendKey(key.character, code: key.code, to: root)
        try await waitForDismissal(session)
        #expect(!performed)
    }

    @Test(arguments: [false, true])
    func returnWithoutASelectionGoesToTheFocusedHeader(inSubmenu: Bool) throws {
        let editor = NSTextView()
        let (session, root) = try presentWithFocusedHeader(editor, highlightsFirstItem: false, shouldHandleMenuKey: { _ in true })
        defer { session.dismiss() }
        if inSubmenu {
            let child = AlternativeMenu(items: [.action("Disabled", isEnabled: false) { _ in }])
            session.updateItems([.submenu("Parent", menu: child)])
            let menu = root.menuView.menuAccessibilityView
            let parent = try #require(menu.accessibilityChildren()?.first as? NSAccessibilityElement)
            try #require(parent.accessibilityPerformPress())
            let panel = try #require(visibleSubmenu(of: root))
            try #require(panel.selection == nil)
        }
        try sendKey("\r", code: 36, to: root)
        #expect(visibleSubmenu(of: root) == nil)
        #expect(root.selection == nil)
        #expect(editor.string == "\n")
        #expect(root.firstResponder === editor)
        #expect(session.isVisible)
    }

    @Test(arguments: ConfirmationKey.plain, [false, true])
    func disabledConfirmationShortcutDoesNotRunALaterDuplicate(key: ConfirmationKey, entersChild: Bool) async throws {
        var actions: [String] = []
        let duplicate = AlternativeMenuItem.action("Duplicate", keyEquivalent: key.character, keyEquivalentModifierMask: []) { _ in
            actions.append("Duplicate")
        }
        let child = AlternativeMenu(items: [.action("Child") { _ in actions.append("Child") }, duplicate])
        let (session, root) = try presentMenu([
            .action("Selected") { _ in actions.append("Selected") },
            .action("Disabled", isEnabled: false, keyEquivalent: key.character, keyEquivalentModifierMask: []) { _ in
                actions.append("Disabled")
            },
            entersChild ? .submenu("Parent", menu: child) : duplicate
        ], highlightsFirstItem: true)
        defer { session.dismiss() }
        if entersChild {
            try sendKey(.downArrow, code: 125, to: root)
            try sendSubmenuArrow(opening: true, to: root)
            try #require(visibleSubmenu(of: root)?.selection == 0)
        }

        // AppKit resolves disabled duplicates differently for a constructed NSEvent.
        let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: key.code, keyDown: true))
        event.flags = []
        NSApp.sendEvent(try #require(NSEvent(cgEvent: event)))
        try await waitForDismissal(session)
        #expect(actions == [entersChild ? "Child" : "Selected"])
    }

    @Test(arguments: [UInt16(117), 122], [false, true])
    func unmatchedFunctionKeysClearOnlyTheActiveMenu(code: UInt16, inChild: Bool) throws {
        let child = AlternativeMenu(items: [.action("Child") { _ in }, .action("Next") { _ in }])
        let (session, root) = try presentMenu([.submenu("Parent", menu: child), .action("Next") { _ in }])
        defer { session.dismiss() }
        try sendKey(.downArrow, code: 125, to: root)
        let active: AlternativeMenuPanel
        if inChild {
            try sendSubmenuArrow(opening: true, to: root)
            active = try #require(visibleSubmenu(of: root))
        } else {
            active = root
        }
        try #require(active.selection == 0)

        try sendKey(code == 117 ? .deleteForward : .f1, code: code, to: root)
        #expect(active.selection == nil)
        #expect(root.selection == (inChild ? 0 : nil))
        try sendKey(.downArrow, code: 125, to: root)
        #expect(active.selection == 0)
    }

    @Test(arguments: [NSEvent.ModifierFlags.control, .option])
    func unboundModifiedEditingKeysCancelAPreview(modifiers: NSEvent.ModifierFlags) async throws {
        let child = AlternativeMenu(items: [.action("Child") { _ in }])
        let (session, root) = try presentMenu([.submenu("Parent", menu: child)])
        defer { session.dismiss() }
        for (key, code) in [("\t", UInt16(48)), ("\u{7f}", 51), (" ", 49)] {
            try sendKey(.downArrow, code: 125, to: root)
            try await waitForSubmenu(at: 0, in: root)
            try sendKey(key, code: code, modifiers: modifiers, to: root)
            #expect(visibleSubmenu(of: root) == nil)
            #expect(root.selection == nil)
            #expect(session.isVisible)
        }
    }

    @Test
    func unboundSymbolsClearTheHighlightButPreserveTheTypedPrefix() throws {
        let (session, root) = try presentMenu([
            .action("Apple") { _ in }, .action("Blue") { _ in }, .action("AB") { _ in }
        ])
        defer { session.dismiss() }
        try sendKey("a", code: 0, at: 10, to: root)
        try #require(root.selection == 0)
        try sendControlKey("\u{1b}", letter: "[", code: 30, to: root)
        #expect(root.selection == 0)
        try sendKey(">", code: 47, modifiers: [.command, .shift], at: 10.1, to: root)
        #expect(root.selection == nil)
        try sendKey("b", code: 11, at: 10.2, to: root)
        #expect(root.selection == 2)
    }

    @Test
    func forwardDeleteEditsTheFocusedHeaderWithoutClearingTheMenuSelection() throws {
        let editor = NSTextView()
        editor.string = "AB"
        let (session, root) = try presentWithFocusedHeader(editor, highlightsFirstItem: true, shouldHandleMenuKey: { _ in true })
        defer { session.dismiss() }
        editor.setSelectedRange(NSRange(location: 1, length: 0))
        try sendKey(.deleteForward, code: 117, to: root)
        #expect(editor.string == "A")
        #expect(root.selection == 0)
        #expect(root.firstResponder === editor)
    }

    @Test(arguments: [false, true])
    func shiftEscapeEndsTitleMatchingWithoutClearingTheSelection(confirms: Bool) async throws {
        var actions: [String] = []
        let (session, root) = try presentMenu([
            .action("Apple") { _ in actions.append("Apple") },
            .action("AB") { _ in },
            .action("A B") { _ in },
            .action("Blue") { _ in }
        ])
        defer { session.dismiss() }
        try sendKey("a", code: 0, at: 10, to: root)
        try #require(root.selection == 0)
        try sendKey("\u{1b}", code: 53, modifiers: .shift, at: 10.1, to: root)
        #expect(root.selection == 0)
        if confirms {
            try sendKey(" ", code: 49, at: 10.2, to: root)
            try await waitForDismissal(session)
            #expect(actions == ["Apple"])
        } else {
            try sendKey("b", code: 11, at: 10.2, to: root)
            #expect(root.selection == 3)
        }
    }

    @Test(arguments: [false, true])
    func keypadClearCancelsBeforeConsultingTheHeaderOrRunningShortcuts(hasHeader: Bool) async throws {
        let session: AlternativeMenuSession
        let root: AlternativeMenuPanel
        if hasHeader {
            (session, root) = try presentWithFocusedHeader(NSTextView(), highlightsFirstItem: false, shouldHandleMenuKey: { _ in
                Issue.record("Clear should cancel tracking before consulting the header")
                return false
            })
        } else {
            (session, root) = try presentMenu([.action("Item") { _ in }])
        }
        defer { session.dismiss() }
        let key = String(NSEvent.SpecialKey.clearLine.unicodeScalar)
        session.updateItems([
            .action("Clear", keyEquivalent: key, keyEquivalentModifierMask: []) { _ in
                Issue.record("Clear should not activate an item")
            }
        ], highlightsFirstItem: !hasHeader)
        try sendKey(.clearLine, code: 71, modifiers: .numericPad, to: root)
        try await waitForDismissal(session)
    }

    @Test(arguments: [NSEvent.ModifierFlags(), .shift, .control, .option, .command])
    func onlyPlainEscapeDismissesBeforeMatchingShortcuts(modifiers: NSEvent.ModifierFlags) async throws {
        var actions: [String] = []
        let (session, root) = try presentMenu([
            .action("Selected") { _ in actions.append("Selected") },
            .action("Shortcut", keyEquivalent: "\u{1b}", keyEquivalentModifierMask: modifiers) { _ in
                actions.append("Shortcut")
            }
        ], highlightsFirstItem: true)
        defer { session.dismiss() }
        try sendKey("\u{1b}", code: 53, modifiers: modifiers, to: root)
        try await waitForDismissal(session)
        #expect(actions == (modifiers.isEmpty ? [] : ["Shortcut"]))
    }

    @Test(arguments: [NSEvent.ModifierFlags.shift, .control, .option, .command])
    func unboundModifiedEscapeKeepsTheMenuInteractive(modifiers: NSEvent.ModifierFlags) throws {
        let (session, root) = try presentMenu([.action("First") { _ in }, .action("Next") { _ in }])
        defer { session.dismiss() }
        try sendKey(.downArrow, code: 125, to: root)
        try sendKey("\u{1b}", code: 53, modifiers: modifiers, to: root)
        #expect(root.selection == (modifiers == .shift ? 0 : nil))
        try sendKey(.downArrow, code: 125, to: root)
        #expect(root.selection == (modifiers == .shift ? 1 : 0))
        #expect(session.isVisible)
    }

    @Test(arguments: [NSEvent.ModifierFlags.control, [.control, .shift]], [false, true])
    func controlReturnDismissesUnlessBoundToAShortcut(modifiers: NSEvent.ModifierFlags, hasShortcut: Bool) async throws {
        var actions: [String] = []
        let (session, root) = try presentMenu([
            .action("Selected") { _ in actions.append("Selected") },
            .action("Shortcut", keyEquivalent: hasShortcut ? "\r" : "", keyEquivalentModifierMask: modifiers) { _ in
                actions.append("Shortcut")
            }
        ])
        defer { session.dismiss() }
        try sendKey(.downArrow, code: 125, to: root)
        try #require(root.selection == 0)
        try sendKey("\r", code: 36, modifiers: modifiers, to: root)
        if hasShortcut {
            try await waitForDismissal(session)
        } else {
            #expect(!session.isVisible)
        }
        #expect(actions == (hasShortcut ? ["Shortcut"] : []))
    }

    @Test(arguments: [NSEvent.ModifierFlags(), .command])
    func jumpingToASubmenuPreviewsItWithoutEnteringIt(modifiers: NSEvent.ModifierFlags) async throws {
        let child = AlternativeMenu(items: [.action("Child") { _ in }])
        let (session, root) = try presentMenu([
            .submenu("First", menu: child),
            .action("Middle", keyEquivalent: String(NSEvent.SpecialKey.end.unicodeScalar)) { _ in
                Issue.record("Navigation must not activate the Command-End shortcut")
            },
            .submenu("Last", menu: child)
        ])
        defer { session.dismiss() }

        for (key, code, row) in [
            (NSEvent.SpecialKey.end, UInt16(119), 2),
            (.home, 115, 0),
            (.pageDown, 121, 2),
            (.pageUp, 116, 0)
        ] {
            try sendKey(key, code: code, modifiers: modifiers, to: root)
            #expect(root.selection == row)
            #expect(root.menuView.expandedRow == nil)
            try await waitForSubmenu(at: row, in: root)
            let preview = try #require(visibleSubmenu(of: root))
            #expect(preview.selection == nil)
            #expect(root.menuView.isSelectionEmphasized)
        }
        try sendKey(.downArrow, code: 125, to: root)
        #expect(root.selection == 1)
        #expect(root.menuView.expandedRow == nil)
    }

    @Test(arguments: [NSEvent.ModifierFlags.shift, .control, .option, .command])
    func modifiedArrowsEnterAndLeaveSubmenus(modifiers: NSEvent.ModifierFlags) throws {
        let child = AlternativeMenu(items: [.action("Child") { _ in }])
        let (session, root) = try presentMenu([
            .submenu("Parent", menu: child),
            .action("Shortcut", keyEquivalent: String(NSEvent.SpecialKey.rightArrow.unicodeScalar)) { _ in
                Issue.record("Navigation must not activate the Command-Right shortcut")
            }
        ], highlightsFirstItem: true)
        defer { session.dismiss() }

        try sendSubmenuArrow(opening: true, modifiers: modifiers, to: root)
        #expect(visibleSubmenu(of: root)?.selection == 0)
        try sendSubmenuArrow(opening: false, modifiers: modifiers, to: root)
        #expect(visibleSubmenu(of: root) == nil)
        #expect(root.selection == 0)
        #expect(root.menuView.isSelectionEmphasized)
    }

    @Test(arguments: [false, true])
    func restoresParentEmphasisAfterEnteringInvisibleSubmenus(hasSeparators: Bool) throws {
        let children: [AlternativeMenuItem] = hasSeparators ? [.separator, .separator] : []
        let (session, root) = try presentMenu([.submenu("Parent", menu: .init(items: children)), .action("Next") { _ in }], highlightsFirstItem: true)
        defer { session.dismiss() }
        try #require(root.isKeyWindow)

        for (key, code, selection, isEmphasized) in [
            (NSEvent.SpecialKey.rightArrow, UInt16(124), 0, false),
            (.leftArrow, UInt16(123), 0, true),
            (.rightArrow, UInt16(124), 0, false),
            (.downArrow, UInt16(125), 1, true)
        ] {
            try sendKey(key, code: code, to: root)

            #expect(session.isVisible)
            #expect(root.selection == selection)
            #expect(root.menuView.expandedRow == nil)
            #expect(root.menuView.isSelectionEmphasized == isEmphasized)
        }
    }

    @Test
    func wheelEventsCancelPendingSubmenusOnlyWhenRowsMove() async throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let root = AlternativeMenuPanel()
        let session = AlternativeMenuSession(root: root)
        defer { session.dismiss() }
        let lineHeight = AlternativeMenuStyle.current.minimumRowHeight
        let count = Int(screen.frame.height / lineHeight) + 5
        var items = Array(repeating: AlternativeMenuItem.action("Item") { _ in }, count: count)
        items[3] = .submenu("Parent", menu: .init(items: [.action("Child") { _ in }]))
        let anchor = NSPoint(x: screen.frame.midX, y: screen.frame.maxY - AlternativeMenuStyle.current.screenEdgeInset)
        session.present(at: anchor, highlightsFirstItem: true, menu: .init(items: items))
        try #require(root.isKeyWindow)
        let row = try #require(root.menuView.rowScreenFrame(2))
        let point = NSPoint(x: row.midX, y: row.midY)
        func scroll(_ delta: Int64, phase: CGScrollPhase? = nil, momentum: CGMomentumScrollPhase = .none) throws {
            try sendScroll(delta, phase: phase, momentum: momentum, at: point, to: root)
        }

        for _ in 0..<3 {
            try sendKey(.downArrow, code: 125, to: root)
        }
        try #require(root.selection == 3)
        try hoverRow(3, in: root)
        try scroll(1, phase: .changed)
        try scroll(-1, phase: .changed)
        try scroll(0, phase: .ended)
        try await waitForSubmenu(at: 3, in: root)

        try sendKey(.upArrow, code: 126, to: root)
        try sendKey(.downArrow, code: 125, to: root)
        let line = -Int64(lineHeight)
        try scroll(2 * line, momentum: .continuous)
        try scroll(line, phase: .changed)
        #expect(root.selection == 3)
        try #require(root.menuView.rowScreenFrame(2) == row)

        try hoverRow(3, in: root)
        try scroll(line, phase: .began)
        try scroll(-9, phase: .changed)
        try scroll(line, phase: .cancelled)
        #expect(root.menuView.rowScreenFrame(2) == row)

        // NSMenu retains the accumulated motion across cancellation and a new gesture.
        try scroll(0, phase: .began)
        try scroll(3, phase: .changed)
        try scroll(-4, phase: .changed)
        #expect(root.menuView.rowScreenFrame(2) == row)
        try scroll(-1, phase: .changed)
        try #require(root.menuView.rowScreenFrame(3) == row)
        try scroll(-10, phase: .changed)
        try scroll(0, phase: .ended)
        try scroll(line, momentum: .end)
        try #require(root.menuView.rowScreenFrame(3) == row)
        try #require(root.selection == 3)
        try await Task.sleep(for: .milliseconds(400))
        #expect(root.menuView.expandedRow == nil)
    }

    @Test(arguments: [false, true])
    func startsANewTypingSequenceWhenEnteringAPreviewedSubmenu(previewsOnPresentation: Bool) async throws {
        let (session, root) = try presentMenu([
            .submenu("Apple", menu: .init(items: [.action("APB") { _ in }, .action("B") { _ in }])),
            .action("P") { _ in }
        ], highlightsFirstItem: previewsOnPresentation)
        defer { session.dismiss() }
        try #require(root.isKeyWindow)
        if previewsOnPresentation {
            try await waitForSubmenu(at: 0, in: root)
        }
        // Keep the typing sequence within the system's timeout regardless of test execution speed.
        try sendKey("a", code: 0, at: 10, to: root)
        if !previewsOnPresentation {
            // An arrow at the first item previews its child without clearing the typing sequence.
            try sendKey(.upArrow, code: 126, to: root)
            try await waitForSubmenu(at: 0, in: root)
        }
        try #require(root.menuView.expandedRow == 0)
        // With typing still in the parent, "ap" matches Apple.
        try sendKey("p", code: 35, at: 10.1, to: root)
        try #require(root.selection == 0)
        let child = try #require(visibleSubmenu(of: root))
        #expect(child.items.first?.title == "APB")
        try sendKey(.carriageReturn, code: 36, to: root)
        try #require(child.selection == 0)
        try sendKey("b", code: 11, at: 10.2, to: root)
        #expect(child.selection == 1)
    }

    @Test(arguments: [false, true], [false, true])
    func accessibilitySelectionDoesNotInterruptTitleMatching(selectsRow: Bool, clearsSelection: Bool) throws {
        let (session, root) = try presentMenu([
            .action("Apple") { _ in },
            .action("A Red") { _ in },
            .action("Blue") { _ in Issue.record("Space must continue the typed title") }
        ])
        defer { session.dismiss() }
        let menu = root.menuView.menuAccessibilityView
        let blue = try #require(menu.accessibilityChildren()?.last as? NSAccessibilityElement)
        try sendKey("a", code: 0, at: 10, to: root)
        try #require(root.selection == 0)
        if selectsRow {
            blue.setAccessibilitySelected(true)
        } else {
            menu.setAccessibilitySelectedChildren([blue])
        }
        try #require(root.selection == 2)
        if clearsSelection {
            blue.setAccessibilitySelected(false)
            try #require(root.selection == nil)
        }
        try sendKey(" ", code: 49, at: 10.1, to: root)
        #expect(root.selection == 1)
    }

    @Test(arguments: [false, true])
    func pointerMovementPreservesTitleMatchingUntilItTimesOut(expired: Bool) async throws {
        var performed = false
        let (session, root) = try presentMenu([
            .action("Apple") { _ in },
            .action("A Red") { _ in },
            .action("Blue") { _ in performed = true }
        ])
        defer { session.dismiss() }
        try hoverRow(2, in: root)
        try sendKey("a", code: 0, at: 10, to: root)
        try #require(root.selection == 0)
        try hoverRow(2, in: root)
        try #require(root.selection == 2)
        try sendKey(" ", code: 49, at: expired ? 20 : 10.1, to: root)
        if expired {
            try await waitForDismissal(session)
            #expect(performed)
        } else {
            #expect(root.selection == 1)
            #expect(!performed)
        }
    }

    @Test
    func returningFromASubmenuResumesTheParentTitleWithoutConfirmingAnAction() throws {
        let (session, root) = try presentMenu([
            .submenu("Apple", menu: .init(items: [.action("Blue") { _ in }])),
            .action("Apricot") { _ in Issue.record("Space must continue the parent title") },
            .action("A Red") { _ in }
        ])
        defer { session.dismiss() }
        try sendKey("a", code: 0, at: 10, to: root)
        try sendSubmenuArrow(opening: true, to: root)
        try #require(visibleSubmenu(of: root) != nil)
        try sendKey("b", code: 11, at: 10.1, to: root)
        try sendSubmenuArrow(opening: false, to: root)
        try sendKey(.downArrow, code: 125, to: root)
        try #require(root.selection == 1)
        try sendKey(" ", code: 49, at: 10.2, to: root)
        #expect(root.selection == 2)
        #expect(visibleSubmenu(of: root) == nil)
    }

    @Test(arguments: [false, true], [false, true])
    func reopeningASubmenuResumesOnlyItsOwnUnexpiredTitle(sibling: Bool, expired: Bool) async throws {
        var performed = false
        let child = AlternativeMenu(items: [.action("Apple") { _ in performed = true }, .action("A Red") { _ in }])
        let (session, root) = try presentMenu([.submenu("First", menu: child), .submenu("Second", menu: child)])
        defer { session.dismiss() }
        try sendKey(.downArrow, code: 125, to: root)
        try sendSubmenuArrow(opening: true, to: root)
        try sendKey("a", code: 0, at: 10, to: root)
        try sendSubmenuArrow(opening: false, to: root)
        if sibling {
            try sendKey(.downArrow, code: 125, to: root)
        }
        try sendSubmenuArrow(opening: true, to: root)
        let reopened = try #require(visibleSubmenu(of: root))
        try #require(reopened.selection == 0)
        try sendKey(" ", code: 49, at: expired ? 20 : 10.1, to: root)
        if sibling || expired {
            try await waitForDismissal(session)
            #expect(performed)
        } else {
            #expect(reopened.selection == 1)
            #expect(!performed)
        }
    }

    @Test
    func closingArrowEditsTheHeaderWhenOnlyAPreviewIsOpen() async throws {
        let editor = NSTextView()
        let (session, root) = try presentWithFocusedHeader(editor, highlightsFirstItem: true, shouldHandleMenuKey: { _ in true })
        defer { session.dismiss() }
        try await waitForSubmenu(at: 0, in: root)
        editor.string = "Clip"
        editor.baseWritingDirection = .leftToRight
        editor.setSelectedRange(NSRange(location: 2, length: 0))

        try sendSubmenuArrow(opening: false, to: root)

        #expect(editor.selectedRange().location == (root.isRightToLeft ? 3 : 1))
        #expect(root.menuView.expandedRow == 0)
    }

    @Test(arguments: [false, true])
    func controlNavigationRespectsTheFocusedHeaderPolicy(routesToMenu: Bool) throws {
        let editor = NSTextView()
        let policy: ((NSEvent) -> Bool)? = routesToMenu ? { _ in true } : nil
        let (session, root) = try presentWithFocusedHeader(editor, highlightsFirstItem: false, shouldHandleMenuKey: policy)
        defer { session.dismiss() }
        try sendKey("\u{e}", code: 45, modifiers: .control, to: root)
        #expect(root.selection == (routesToMenu ? 0 : nil))
        #expect(root.firstResponder === editor)
    }

    @Test(arguments: [false, true])
    func enteringAHoveredPreviewRespectsTheHeaderKeyPolicy(usesDefaultPolicy: Bool) async throws {
        let policy: ((NSEvent) -> Bool)? = usesDefaultPolicy ? nil : { _ in false }
        let editor = NSTextView()
        let (session, root) = try presentWithFocusedHeader(editor, highlightsFirstItem: false, shouldHandleMenuKey: policy)
        defer { session.dismiss() }
        try hoverRow(0, in: root)
        try await waitForSubmenu(at: 0, in: root)
        let child = try #require(visibleSubmenu(of: root))
        #expect(child.items.first?.title == "Header test child")

        try sendSubmenuArrow(opening: true, to: root)

        #expect(child.selection == (usesDefaultPolicy ? 0 : nil))
        #expect(root.firstResponder === editor)
    }

    enum SubmenuInput: CaseIterable {
        case hover, openingArrow, returnKey
    }

    @Test(arguments: SubmenuInput.allCases, [false, true])
    func enteringASubmenuWithAFocusedHeaderSuppressesParentMomentum(input: SubmenuInput, waitsForPreview: Bool) async throws {
        let editor = NSTextView()
        // The default policy only routes the opening arrow to an existing preview.
        let policy: ((NSEvent) -> Bool)? = waitsForPreview && input != .returnKey ? nil : { _ in true }
        let (session, root) = try presentWithFocusedHeader(editor, highlightsFirstItem: false, shouldHandleMenuKey: policy)
        defer { session.dismiss() }
        session.updateItems(root.items + Array(repeating: .action("Item") { _ in }, count: 500))
        let row = try #require(root.menuView.rowScreenFrame(0))
        let point = NSPoint(x: row.midX, y: row.midY)
        try sendMouse(.mouseMoved, at: point, to: root)
        if waitsForPreview {
            try await waitForSubmenu(at: 0, in: root)
        } else {
            try #require(visibleSubmenu(of: root) == nil)
        }
        switch input {
        case .hover:
            break
        case .openingArrow:
            try sendSubmenuArrow(opening: true, to: root)
        case .returnKey:
            try sendKey(.carriageReturn, code: 36, to: root)
        }

        if input != .hover {
            let child = try #require(visibleSubmenu(of: root))
            try #require(child.selection == 0)
            try sendScroll(-48, momentum: .continuous, at: point, to: root)
            #expect(root.menuView.rowScreenFrame(0) == row)
            #expect(child.isVisible)
            #expect(child.selection == 0)
            #expect(root.firstResponder === editor)
            try sendMouse(.mouseMoved, at: NSPoint(x: point.x + 1, y: point.y), to: root)
        }

        try sendScroll(-48, momentum: .continuous, at: point, to: root)
        #expect(root.menuView.rowScreenFrame(0) != row)
        #expect(visibleSubmenu(of: root) == nil)
        #expect(root.firstResponder === editor)
    }

    @Test(arguments: [nil, false, true] as [Bool?])
    func textInputInTheHeaderPreservesThePendingPreview(handlesMenuKey: Bool?) async throws {
        let policy: ((NSEvent) -> Bool)? = handlesMenuKey.map { handlesKey in { _ in handlesKey } }
        let editor = NSTextView()
        let (session, root) = try presentWithFocusedHeader(editor, highlightsFirstItem: true, shouldHandleMenuKey: policy)
        defer { session.dismiss() }
        try #require(root.menuView.expandedRow == nil)

        try sendKey("x", code: 7, to: root)

        #expect(editor.string == "x")
        try await waitForSubmenu(at: 0, in: root)
        #expect(root.firstResponder === editor)
    }

    @Test(arguments: [false, true], [false, true])
    func replacingResultsAfterNavigationRequiresPointerMovement(movesPointer: Bool, scrolls: Bool) async throws {
        let editor = NSTextView()
        let (session, root) = try presentWithFocusedHeader(editor, highlightsFirstItem: false, shouldHandleMenuKey: { _ in true })
        defer { session.dismiss() }
        session.updateItems(Array(repeating: .action("Previous") { _ in }, count: 500))
        try hoverRow(1, in: root)
        try sendKey(.downArrow, code: 125, to: root)
        try #require(root.selection == 2)

        // A pending search finishes while the pointer is still over the second row.
        let row = try #require(root.menuView.rowScreenFrame(1))
        var actions: [Int] = []
        let results = (0..<500).map { index in
            AlternativeMenuItem.action("Result \(index)") { _ in actions.append(index) }
        }
        session.updateItems(results, highlightsFirstItem: true)
        try #require(root.firstResponder === editor)
        try #require(root.selection == 0)
        let point = NSPoint(x: row.midX + (movesPointer ? 1 : 0), y: row.midY)
        try #require(root.rowIndex(at: point) == 1)
        if movesPointer { try sendMouse(.mouseMoved, at: point, to: root) }
        if scrolls {
            let before = try #require(root.menuView.rowScreenFrame(1))
            try sendScroll(-48, momentum: .continuous, at: point, to: root)
            #expect((root.menuView.rowScreenFrame(1) != before) == movesPointer)
            #expect(root.firstResponder === editor)
        } else {
            try sendMouse(.leftMouseDown, at: point, to: root)
            try sendMouse(.leftMouseUp, at: point, to: root)
            try await waitForDismissal(session)
            #expect(actions == (movesPointer ? [1] : []))
        }
    }

    @Test
    func updatesWhileScrolledKeepTheEditorAndReplaceTheAccessibilityRows() throws {
        let editor = NSTextView()
        let (session, root) = try presentWithFocusedHeader(editor, highlightsFirstItem: false, shouldHandleMenuKey: nil)
        defer { session.dismiss() }
        editor.string = "Search"
        let selection = NSRange(location: 2, length: 3)
        editor.setSelectedRange(selection)
        let items = (0..<500).map { index in AlternativeMenuItem.action("Row \(index)") { _ in } }
        session.updateItems(items)
        root.moveToEdge(bottom: true)
        let accessibility = root.menuView.menuAccessibilityView
        let oldRow = try #require(accessibility.accessibilitySelectedChildren()?.first as? NSAccessibilityElement)
        try #require(oldRow.accessibilityTitle() == "Row 499")
        try #require(!oldRow.accessibilityFrame().isEmpty)

        for count in [0, 1, items.count, 0] {
            session.updateItems(Array(items.prefix(count)), highlightsFirstItem: true)
            #expect(session.isVisible)
            #expect(root.firstResponder === editor)
            #expect(editor.selectedRange() == selection)
            #expect(root.selection == (count == 0 ? nil : 0))
            #expect(accessibility.accessibilityChildren()?.count == count)
            #expect(oldRow.accessibilityFrame().isEmpty)
            #expect(!oldRow.accessibilityPerformPress())
            if count > 0 {
                let frame = try #require(root.menuView.rowScreenFrame(0))
                #expect(frame.maxY == root.frame.maxY - root.menuView.viewportTopInset)
                #expect(root.rowIndex(at: NSPoint(x: frame.midX, y: frame.midY)) == 0)
            }
        }
    }

    private func presentWithFocusedHeader(
        _ editor: NSTextView,
        highlightsFirstItem: Bool,
        shouldHandleMenuKey: ((NSEvent) -> Bool)?
    ) throws -> (AlternativeMenuSession, AlternativeMenuPanel) {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let header = AlternativeMenuHeader(height: 30, minimumWidth: 240) { HeaderEditor(view: editor) }
        let root = AlternativeMenuPanel(header: header)
        let session = AlternativeMenuSession(root: root, shouldHandleMenuKey: shouldHandleMenuKey)
        session.present(
            at: NSPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY),
            highlightsFirstItem: highlightsFirstItem,
            menu: .init(items: [.submenu("Folder", menu: .init(items: [.action("Header test child") { _ in }]))])
        )
        try #require(root.makeFirstResponder(editor))
        try #require(root.isHeaderControlFocused)
        return (session, root)
    }

    private struct HeaderEditor: NSViewRepresentable {
        let view: NSTextView

        func makeNSView(context: Context) -> NSTextView { view }
        func updateNSView(_ view: NSTextView, context: Context) {}
    }
}

private extension AlternativeMenuSessionTests {
    func threePagesOfDisabledRows() throws -> [AlternativeMenuItem] {
        let page = try MenuTestScreen().rowsPerScreen + 1
        return Array(repeating: .action("Disabled", isEnabled: false) { _ in }, count: page * 3)
    }

    func presentMenu(
        _ items: [AlternativeMenuItem], at point: NSPoint? = nil, highlightsFirstItem: Bool = false
    ) throws -> (AlternativeMenuSession, AlternativeMenuPanel) {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let root = AlternativeMenuPanel()
        let session = AlternativeMenuSession(root: root, mouseLocation: { .zero })
        session.present(
            at: point ?? NSPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY),
            highlightsFirstItem: highlightsFirstItem,
            menu: .init(items: items)
        )
        return (session, root)
    }

    func visibleSubmenu(of parent: AlternativeMenuPanel) -> AlternativeMenuPanel? {
        parent.childWindows?.compactMap { $0 as? AlternativeMenuPanel }.first(where: \.isVisible)
    }

    func pendingTooltip(in panel: AlternativeMenuPanel) -> Task<Void, Never>? {
        Mirror(reflecting: panel.toolTip).descendant("pending") as? Task<Void, Never>
    }

    func hoverRow(_ index: Int, in panel: AlternativeMenuPanel) throws {
        let row = try #require(panel.menuView.rowScreenFrame(index))
        try sendMouse(.mouseMoved, at: NSPoint(x: row.midX, y: row.midY), to: panel)
    }

    func sendMouse(_ type: NSEvent.EventType, at point: NSPoint, modifiers: NSEvent.ModifierFlags = [], to panel: AlternativeMenuPanel) throws {
        let event = try #require(NSEvent.mouseEvent(
            with: type,
            location: panel.convertPoint(fromScreen: point),
            modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: panel.windowNumber, context: nil,
            eventNumber: 0,
            clickCount: type == .mouseMoved ? 0 : 1,
            pressure: 0
        ))
        NSApp.sendEvent(event)
    }

    func sendScroll(
        _ delta: Int64, phase: CGScrollPhase? = nil, momentum: CGMomentumScrollPhase = .none,
        at point: NSPoint, to panel: AlternativeMenuPanel
    ) throws {
        // Start with a window-targeted event so the session's local monitor receives the wheel.
        let wheel = try #require(NSEvent.mouseEvent(
            with: .mouseMoved, location: panel.convertPoint(fromScreen: point), modifierFlags: [], timestamp: 0,
            windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0
        )?.cgEvent?.copy())
        wheel.type = .scrollWheel
        wheel.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        wheel.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: delta)
        wheel.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase?.rawValue ?? 0))
        wheel.setIntegerValueField(.scrollWheelEventMomentumPhase, value: Int64(momentum.rawValue))
        let event = try #require(NSEvent(cgEvent: wheel))
        try #require(event.window === panel)
        NSApp.sendEvent(event)
    }

    func sendControlKey(_ character: String, letter: String, code: UInt16, to panel: AlternativeMenuPanel) throws {
        try sendKey(character, code: code, modifiers: .control, ignoringModifiers: letter, to: panel)
    }

    func sendVerticalArrow(
        down: Bool, modifiers: NSEvent.ModifierFlags = [], isARepeat: Bool = false, to panel: AlternativeMenuPanel
    ) throws {
        try sendKey(down ? .downArrow : .upArrow, code: down ? 125 : 126, modifiers: modifiers, isARepeat: isARepeat, to: panel)
    }

    func sendSubmenuArrow(opening: Bool, modifiers: NSEvent.ModifierFlags = [], to panel: AlternativeMenuPanel) throws {
        let left = opening ? panel.isRightToLeft : !panel.isRightToLeft
        try sendKey(left ? .leftArrow : .rightArrow, code: left ? 123 : 124, modifiers: modifiers, to: panel)
    }

    func sendKey(
        _ key: NSEvent.SpecialKey, code: UInt16, modifiers: NSEvent.ModifierFlags = [],
        isARepeat: Bool = false, to panel: AlternativeMenuPanel
    ) throws {
        try sendKey(String(key.unicodeScalar), code: code, modifiers: modifiers, isARepeat: isARepeat, to: panel)
    }

    func sendKey(
        _ characters: String, code: UInt16, modifiers: NSEvent.ModifierFlags = [], ignoringModifiers: String? = nil,
        isARepeat: Bool = false, at timestamp: TimeInterval = 0, to panel: AlternativeMenuPanel
    ) throws {
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero, modifierFlags: modifiers, timestamp: timestamp,
            windowNumber: panel.windowNumber, context: nil,
            characters: characters,
            charactersIgnoringModifiers: ignoringModifiers ?? characters,
            isARepeat: isARepeat,
            keyCode: code
        ))
        NSApp.sendEvent(event)
    }

    func waitForDismissal(_ session: AlternativeMenuSession) async throws {
        let deadline = ContinuousClock.now + .seconds(2)
        while session.isVisible, .now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!session.isVisible)
    }

    func waitForSubmenu(at row: Int, in panel: AlternativeMenuPanel) async throws {
        let deadline = ContinuousClock.now + .seconds(2)
        while panel.menuView.expandedRow != row, .now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(panel.menuView.expandedRow == row)
    }
}
