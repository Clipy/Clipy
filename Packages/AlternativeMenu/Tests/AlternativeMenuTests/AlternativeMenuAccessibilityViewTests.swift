//
//  AlternativeMenuAccessibilityViewTests.swift
//  AlternativeMenu
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import Testing

@testable import AlternativeMenu

@MainActor
struct AlternativeMenuAccessibilityViewTests {
    @Test
    func exposesMenuRowsWithTheirLiveSelectionAndExpansion() throws {
        let view = AlternativeMenuView(header: nil)
        let menu = view.menuAccessibilityView
        let items: [AlternativeMenuItem] = [
            .action("Open", keyEquivalent: "o", toolTip: "Opens the item") { _ in },
            .separator,
            .action("Unavailable", isEnabled: false) { _ in },
            .submenu("Submenu", menu: .init(items: [.action("Child") { _ in }]))
        ]
        let matcher = AlternativeMenuKeyEquivalentMatcher()
        matcher.updateItems(items)
        view.setRows(items, selectedIndex: 0) { matcher.display(at: [$0]) }
        let rows = try #require(menu.accessibilityChildren() as? [NSAccessibilityElement])
        try #require(rows.count == 3)

        #expect(menu.accessibilityRole() == .menu)
        #expect(menu.accessibilityTitle() == NSAccessibility.Role.menu.description(with: nil))
        #expect(rows[0].accessibilityRole() == .menuItem)
        #expect(rows[0].accessibilityTitle() == "Open")
        #expect(rows[0].accessibilityHelp() == "Opens the item")
        #expect(rows[0].accessibilityValue() as? String == "⌘O")
        #expect(rows[0].accessibilityParent() as? AlternativeMenuAccessibilityView === menu)
        #expect(rows[0].isAccessibilitySelected())
        #expect(!rows[1].isAccessibilityEnabled())
        #expect(!rows[1].accessibilityPerformPress())
        #expect(!rows[2].isAccessibilityExpanded())

        view.setSelection(3)
        view.setExpandedRow(3)
        #expect(!rows[0].isAccessibilitySelected())
        #expect(rows[2].isAccessibilitySelected())
        #expect(rows[2].isAccessibilityExpanded())
        #expect(menu.accessibilitySelectedChildren()?.first as? NSAccessibilityElement === rows[2])

        view.hidesSelection = true
        #expect(view.selection == 3)
        #expect(rows[2].isAccessibilitySelected())
        #expect(menu.accessibilitySelectedChildren()?.first as? NSAccessibilityElement === rows[2])
    }

    @Test
    func performsActionsOnlyForTheCurrentPresentation() throws {
        let view = AlternativeMenuView(header: nil)
        let window = UnorderedWindow(
            contentRect: NSRect(x: 0, y: 0, width: 240, height: 100),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.contentView = view
        let menu = view.menuAccessibilityView
        var pressed: [Int] = []
        var cancellations = 0
        view.onActivateRow = { pressed.append($0) }
        view.onCancelMenu = { cancellations += 1 }
        view.setRows([.action("Previous") { _ in }], selectedIndex: nil)
        let previous = try #require(menu.accessibilityChildren()?.first as? NSAccessibilityElement)
        #expect(!previous.accessibilityPerformPress())
        #expect(!menu.accessibilityPerformCancel())

        window.reportsVisible = true
        view.setRows([.action("Current") { _ in }], selectedIndex: nil)
        let current = try #require(menu.accessibilityChildren()?.first as? NSAccessibilityElement)
        #expect(previous.accessibilityFrame().isEmpty)
        #expect(!previous.accessibilityPerformPress())
        #expect(!previous.accessibilityPerformCancel())
        #expect(current.accessibilityFrame() == view.rowScreenFrame(0))
        #expect(current.accessibilityPerformPress())
        #expect(current.accessibilityPerformCancel())
        #expect(pressed == [0])
        #expect(cancellations == 1)
    }

    @Test
    func exposesFullFramesAndRevealsOffscreenRowsWithoutPerformingActions() throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let root = AlternativeMenuPanel()
        let session = AlternativeMenuSession(root: root, mouseLocation: { .zero })
        defer { session.dismiss() }
        let line = AlternativeMenuStyle.current.minimumRowHeight
        let count = Int(screen.frame.height / line) + 30
        var performed = false
        session.present(
            at: NSPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY),
            menu: .init(items: (0..<count).map { index in
                .action("Row \(index)", isEnabled: index != 1) { _ in performed = true }
            })
        )
        let menu = root.menuView.menuAccessibilityView
        let rows = try #require(menu.accessibilityVisibleChildren() as? [NSAccessibilityElement])
        try #require(rows.count == count)
        let first = rows[0]
        let last = rows[count - 1]
        #expect(menu.accessibilityFrame() == root.frame)
        #expect(root.menuView.rowScreenFrame(count - 1) == nil)
        let offscreen = last.accessibilityFrame()
        #expect(offscreen.height == line)
        #expect(offscreen.width == root.frame.width)
        #expect(offscreen.maxY < root.frame.minY)
        for verticalPosition in [offscreen.minY, offscreen.midY] {
            let point = NSPoint(x: offscreen.midX, y: verticalPosition)
            #expect(menu.accessibilityHitTest(point) as? NSAccessibilityElement === last)
            #expect(root.rowIndex(at: point) == nil)
        }
        let outside = NSPoint(x: offscreen.maxX, y: offscreen.midY)
        #expect(menu.accessibilityHitTest(outside) as? NSAccessibilityElement == nil)

        menu.setAccessibilitySelectedChildren([last, first])
        #expect(root.selection == count - 1)
        #expect(root.menuView.rowScreenFrame(count - 1) == nil)

        last.setAccessibilitySelected(true)
        #expect(root.selection == count - 1)
        #expect(last.accessibilityFrame() == root.menuView.rowScreenFrame(count - 1))
        #expect(first.accessibilityFrame().minY > root.frame.maxY)
        #expect(menu.accessibilitySelectedChildren()?.first as? NSAccessibilityElement === last)
        first.setAccessibilitySelected(false)
        #expect(root.selection == count - 1)

        rows[1].setAccessibilitySelected(true)
        #expect(rows[1].accessibilityFrame() == root.menuView.rowScreenFrame(1))
        #expect(root.selection == nil)
        first.setAccessibilitySelected(true)
        rows[1].setAccessibilitySelected(true)
        #expect(root.selection == 0)
        first.setAccessibilitySelected(false)
        #expect(root.selection == nil)

        menu.setAccessibilitySelectedChildren([first])
        #expect(root.selection == 0)
        #expect(first.accessibilityFrame() == root.menuView.rowScreenFrame(0))
        menu.setAccessibilitySelectedChildren([])
        #expect(first.isAccessibilitySelected())
        menu.setAccessibilitySelectedChildren([rows[1]])
        #expect(root.selection == nil)
        #expect(session.isVisible)
        #expect(!performed)

        session.updateItems([.action("New") { _ in performed = true }])
        first.setAccessibilitySelected(true)
        menu.setAccessibilitySelectedChildren([first])
        #expect(root.selection == nil)
        #expect(first.accessibilityFrame().isEmpty)
        #expect(!first.accessibilityPerformPress())
        #expect(menu.accessibilityVisibleChildren()?.count == 1)
        #expect(!performed)
    }

    @Test
    func anOffscreenAccessibilitySelectionSurvivesADisabledRowRequestOnlyWithoutScrolling() throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let root = AlternativeMenuPanel()
        let session = AlternativeMenuSession(root: root, mouseLocation: { .zero })
        defer { session.dismiss() }
        let count = Int(screen.frame.height / AlternativeMenuStyle.current.minimumRowHeight) * 2
        var items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: count)
        let disabled = AlternativeMenuItem.action("Disabled", isEnabled: false) { _ in }
        items[1] = disabled
        items.append(disabled)
        session.present(at: NSPoint(x: screen.frame.midX, y: screen.frame.midY), menu: .init(items: items))
        let menu = root.menuView.menuAccessibilityView
        let rows = try #require(menu.accessibilityChildren() as? [NSAccessibilityElement])
        menu.setAccessibilitySelectedChildren([rows[count - 1]])
        try #require(root.menuView.rowScreenFrame(count - 1) == nil)

        rows[1].setAccessibilitySelected(true)
        #expect(root.selection == count - 1)
        rows[count].setAccessibilitySelected(true)
        #expect(root.menuView.rowScreenFrame(count - 1) != nil)
        #expect(root.selection == nil)
    }

    @Test
    func openingArrowEntersAnOffscreenAccessibilitySelectionWithoutScrolling() throws {
        _ = NSApplication.shared
        let primary = try #require(NSScreen.screens.first)
        let screen = try #require(NSScreen.screens.last)
        let root = AlternativeMenuPanel()
        let session = AlternativeMenuSession(root: root)
        defer { session.dismiss() }
        let style = AlternativeMenuStyle.current
        let count = Int(screen.frame.height / style.minimumRowHeight) + 30
        var items = Array(repeating: AlternativeMenuItem.action("Row") { _ in }, count: count)
        items.append(.submenu("Parent", menu: .init(items: [.action("Child") { _ in }])))
        session.present(
            at: NSPoint(x: screen.frame.midX, y: screen.frame.maxY - style.screenEdgeInset - style.padding),
            menu: .init(items: items)
        )
        let menu = root.menuView.menuAccessibilityView
        let parent = try #require(menu.accessibilityChildren()?.last as? NSAccessibilityElement)
        let offscreen = parent.accessibilityFrame()
        menu.setAccessibilitySelectedChildren([parent])
        try #require(root.selection == count)
        try #require(root.menuView.rowScreenFrame(count) == nil)

        let arrow: NSEvent.SpecialKey = root.isRightToLeft ? .leftArrow : .rightArrow
        let characters = String(arrow.unicodeScalar)
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: root.windowNumber, context: nil,
            characters: characters, charactersIgnoringModifiers: characters,
            isARepeat: false, keyCode: root.isRightToLeft ? 123 : 124
        ))
        #expect(session.handleKey(event))

        let child = try #require(root.childWindows?.first as? AlternativeMenuPanel)
        #expect(child.isVisible)
        #expect(child.selection == 0)
        #expect(parent.isAccessibilityExpanded())
        #expect(parent.accessibilityFrame() == offscreen)
        #expect(root.menuView.rowScreenFrame(count) == nil)
        #expect(child.frame.minX == -style.padding)
        #expect(child.frame.minY == primary.visibleFrame.minY + style.screenEdgeInset)
        #expect(child.frame.width == ceil(child.menuView.preferredWidth) - style.padding - style.screenEdgeInset)
    }

    @Test(arguments: [true, false])
    func accessibilitySelectionClosesAnUnrelatedChildAndDoesNotEnterTheNewOne(siblingEnabled: Bool) async throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let root = AlternativeMenuPanel()
        let session = AlternativeMenuSession(root: root)
        defer { session.dismiss() }
        let child = AlternativeMenu(items: [.action("Action") { _ in }])
        session.present(
            at: NSPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY),
            menu: .init(items: [.submenu("First", menu: child), .submenu("Second", menu: child, isEnabled: siblingEnabled)])
        )
        let rows = try #require(root.menuView.menuAccessibilityView.accessibilityChildren() as? [NSAccessibilityElement])
        try #require(rows.count == 2)
        try #require(rows[0].accessibilityPerformPress())
        #expect(rows[0].isAccessibilityExpanded())
        rows[1].setAccessibilitySelected(true)
        #expect(!rows[0].isAccessibilityExpanded())
        #expect(root.selection == (siblingEnabled ? 1 : 0))
        try await Task.sleep(for: .milliseconds(350))
        #expect(root.menuView.expandedRow == nil)
        #expect(root.menuView.isSelectionEmphasized)
    }

    @Test
    func exposesThePreparedShortcutInTheInitialAccessibilityValue() throws {
        let view = AlternativeMenuView(header: nil)
        let item = AlternativeMenuItem.action("Shortcut", keyEquivalent: "[") { _ in }
        view.setRows([item], selectedIndex: nil) { _ in AlternativeMenuKeyEquivalent.display(for: "]", modifiers: .command) }

        let row = try #require(view.menuAccessibilityView.accessibilityChildren()?.first as? NSAccessibilityElement)
        #expect(row.accessibilityValue() as? String == "⌘]")
    }

    @Test(arguments: [false, true], [false, true])
    func exposesSubmenuEnabledStateAndOnlyPressesEnabledRows(isEnabled: Bool, hasChildren: Bool) throws {
        let children: [AlternativeMenuItem] = hasChildren ? [.action("Child") { _ in }] : []
        let view = AlternativeMenuView(header: nil)
        let window = UnorderedWindow(
            contentRect: NSRect(x: 0, y: 0, width: 240, height: 100),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.contentView = view
        window.reportsVisible = true
        var pressed: [Int] = []
        view.onActivateRow = { pressed.append($0) }
        view.setRows([.submenu("Submenu", menu: .init(items: children), isEnabled: isEnabled)], selectedIndex: nil)
        let row = try #require(view.menuAccessibilityView.accessibilityChildren()?.first as? NSAccessibilityElement)

        #expect(row.isAccessibilityEnabled() == isEnabled)
        #expect(!row.isAccessibilityExpanded())
        #expect(row.isAccessibilitySelectorAllowed(#selector(NSAccessibilityElement.isAccessibilityExpanded)))
        #expect(row.accessibilityPerformPress() == isEnabled)
        #expect(pressed == (isEnabled ? [0] : []))
    }

    private final class UnorderedWindow: NSWindow {
        var reportsVisible = false
        override var isVisible: Bool { reportsVisible }
    }
}
