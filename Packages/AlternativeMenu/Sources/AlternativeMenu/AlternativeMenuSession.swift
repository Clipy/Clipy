// swiftlint:disable file_length

//
//  AlternativeMenuSession.swift
//  AlternativeMenu
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit

/// Presents a reusable popup menu and coordinates its open submenu chain.
///
/// Create and retain a session on the main actor while the menu is in use.
/// Presentation returns without entering a blocking menu-tracking loop, allowing
/// controls in a custom header to use the application's normal input handling.
/// The session owns its windows, event monitors, and pending interaction tasks;
/// releasing it dismisses the current presentation.
///
/// Each session presents one root menu at a time. Calling
/// ``present(at:highlightsFirstItem:event:menu:)`` again replaces that presentation,
/// including its submenus. The caller supplies menu contents and enabled states;
/// ``updateItems(_:highlightsFirstItem:)`` replaces them while the popup is open.
///
/// Item actions run on the main actor after the menu closes and the `onDismiss`
/// callback returns. Explicit dismissal or reopening cancels an action that is
/// still waiting for its confirmation animation to finish.
@MainActor
public final class AlternativeMenuSession {
    /// One child in the open chain, ordered from the root's child to the deepest menu.
    private struct Submenu {
        let panel: AlternativeMenuPanel
        /// The row in the preceding panel that owns this child menu.
        let parentRow: Int
        var hasBeenHovered = false
    }

    /// A delayed submenu opening or a grace period for moving diagonally into a child.
    private enum SubmenuTransition: Equatable {
        case open(AlternativeMenuPanel, Int)
        case aim
    }

    private struct PendingSubmenuTransition {
        let transition: SubmenuTransition
        let task: Task<Void, Never>
        var clearsSelection = false
    }

    private var root: AlternativeMenuPanel
    /// Receives menu navigation even when a child is visible as a preview.
    private var activePanel: AlternativeMenuPanel
    private let keyEquivalentMatcher = AlternativeMenuKeyEquivalentMatcher()
    // NSMenu keeps each menu's typing sequence when returning from a child
    // or reopening it. Siblings may share a panel, so key by the menu path.
    private var typingSelections: [[Int]: AlternativeMenuTypingSelection] = [:]
    private let passesScrollWheelToHeader: Bool
    private let shouldHandleMenuKey: ((NSEvent) -> Bool)?
    private let mouseLocation: () -> NSPoint
    private let onDismiss: (() -> Void)?
    private var submenus: [Submenu] = []
    /// Keep one hidden submenu window for the next sibling while this presentation is open.
    private var reusableSubmenuPanel: AlternativeMenuPanel?
    /// Marks an active presentation, including setup before the root is visible.
    private var isPresented = false
    private var eventMonitors: [Any] = []
    /// Keyboard navigation invalidates the previous pointer position until
    /// the next movement. Momentum must not replace a keyboard selection.
    private var lastPointer: NSPoint?
    private var hoveredPanel: AlternativeMenuPanel?
    /// Tracks a press that began on a menu row or was passed to `present`.
    private var trackingRowPress = false
    /// Keeps a mouse-down-opened menu visible when that press ends without dragging.
    /// The first stationary click after opening follows the same rule.
    private var isOpeningMousePress = false
    private var pendingSubmenuTransition: PendingSubmenuTransition?
    private var edgeScrollTask: Task<Void, Never>?
    /// Blocks menu interaction during a fade and allows reopening to cancel pending actions.
    private var dismissalTask: Task<Void, Never>?

    /// Whether AppKit considers the root popup window visible.
    ///
    /// This remains `true` during confirmation and dismissal animations, until the
    /// window is hidden. It does not indicate whether menu input or item updates
    /// are currently accepted.
    public var isVisible: Bool { root.isVisible }

    /// Whether the root menu currently has a highlighted item, from keyboard or pointer input.
    /// Returns `false` after dismissal or when selection has been cleared.
    public var hasHighlightedItem: Bool { root.selection != nil }

    /// Whether pressing Up or Down at an edge selects the opposite end of the active menu.
    /// Key repeats always stop at the edge. Defaults to `false`.
    public var isVerticalArrowKeyNavigationLoopingEnabled = false // swiftlint:disable:this identifier_name

    /// Creates a session without a custom header. Creating it does not show a menu.
    ///
    /// - Parameters:
    ///   - minimumSymbolColumnWidth: Minimum width, in points, reserved for SF Symbol
    ///     columns in the root menu and its submenus. Must be finite and nonnegative.
    ///     Zero sizes columns to their contents; a larger value can keep icons and
    ///     titles aligned across item updates.
    ///   - onDismiss: A callback retained by the session and called synchronously on
    ///     the main actor after a presentation's windows are hidden and event monitors removed.
    ///     It runs for activation, cancellation, replacement, and a presentation that
    ///     cannot be shown. For activation, it runs before the item's action.
    ///     Calling `dismiss()` on an inactive session does not call it again.
    public convenience init(minimumSymbolColumnWidth: CGFloat = 0, onDismiss: (() -> Void)? = nil) {
        self.init(root: AlternativeMenuPanel(minimumSymbolColumnWidth: minimumSymbolColumnWidth), onDismiss: onDismiss)
    }

    /// Connects a root panel and its optional header input policy to the shared lifecycle.
    init(
        root: AlternativeMenuPanel,
        passesScrollWheelToHeader: Bool = true,
        shouldHandleMenuKey: ((NSEvent) -> Bool)? = nil,
        mouseLocation: @escaping () -> NSPoint = { NSEvent.mouseLocation },
        onDismiss: (() -> Void)? = nil
    ) {
        self.root = root
        self.activePanel = root
        self.passesScrollWheelToHeader = passesScrollWheelToHeader
        self.shouldHandleMenuKey = shouldHandleMenuKey
        self.mouseLocation = mouseLocation
        self.onDismiss = onDismiss
        configureRoot()
    }

    isolated deinit {
        dismiss()
    }

    // MARK: - Presentation

    /// Shows a menu near a screen position and returns without waiting for a selection.
    ///
    /// Any existing presentation is dismissed first, including its pending action,
    /// and its `onDismiss` callback runs. If that callback leaves another menu open
    /// on this session, that presentation takes precedence and this call stops.
    ///
    /// An empty or separator-only menu is shown only with a custom header.
    /// Otherwise, or if no screen is available, the presentation ends and calls
    /// `onDismiss` even though no popup became visible.
    ///
    /// - Parameters:
    ///   - point: An anchor in AppKit's global screen coordinates, in points.
    ///     Defaults to the current pointer location. Placement is adjusted to fit
    ///     the screen and may open above the anchor when space below is limited.
    ///   - anchorsToFirstItem: Whether to align the top of the item area with the
    ///     anchor, placing the custom header above it. Defaults to `false` and has
    ///     no effect without a header. Screen constraints and opening above the
    ///     anchor take precedence over this alignment. Does not change selection.
    ///   - highlightsFirstItem: Whether to select and reveal the first enabled
    ///     action or submenu parent, opening its submenu after the usual delay.
    ///     The default leaves the menu unselected. Selection skips headers,
    ///     separators, and disabled items.
    ///   - event: The initiating left-mouse-down event, when opening from a press.
    ///     Passing it lets the user drag into a row and release to activate it.
    ///     Releasing without dragging keeps the menu open. Other event types do
    ///     not start this press-and-drag interaction.
    ///   - menu: The root contents, including actions and nested submenu contents.
    public func present(
        at point: NSPoint = NSEvent.mouseLocation,
        anchorsToFirstItem: Bool = false,
        highlightsFirstItem: Bool = false,
        event: NSEvent? = nil,
        menu: AlternativeMenu
    ) {
        dismiss()
        // The dismissal callback may have opened another menu on this session.
        guard !isPresented else {
            return
        }
        // Removing a full-screen Space can leave a hidden all-Spaces panel on its previous desktop.
        if !root.isOnActiveSpace {
            root = AlternativeMenuPanel(replacing: root)
            activePanel = root
            configureRoot()
        }
        isPresented = true
        lastPointer = mouseLocation()
        let font = menu.font ?? AlternativeMenuStyle.menuFont
        root.menuView.fontMetrics = .init(font: font)
        keyEquivalentMatcher.updateItems(menu.items, font: font)
        root.setItems(menu.items, highlightsFirstItem: highlightsFirstItem) { keyEquivalentMatcher.display(at: [$0]) }
        root.open(at: point, anchorsToFirstItem: anchorsToFirstItem)
        guard root.isVisible else {
            dismiss()
            return
        }
        trackingRowPress = event?.type == .leftMouseDown
        isOpeningMousePress = true
        startMonitoring()
        updateSubmenuForSelection(in: root, opensSubmenu: true)
    }

    /// Replaces the current root contents, selection, and shortcut mappings.
    ///
    /// Closes all submenus and resets scrolling, typing selection, and pending
    /// pointer interactions. Previous item identity and selection are not preserved.
    /// The custom header, if any, is retained. The popup can widen to fit new items
    /// but does not shrink in width during a presentation, subject to screen bounds.
    ///
    /// Passing an empty array or only separators dismisses a menu without a header;
    /// a menu with a header remains open. Calls while inactive or during a
    /// confirmation/dismissal animation are ignored, not queued for later.
    ///
    /// - Parameters:
    ///   - items: The complete replacement contents. The caller supplies each item's
    ///     enabled state; the session does not perform responder-chain validation.
    ///   - highlightsFirstItem: Whether to select and reveal the first enabled action
    ///     or submenu parent, opening its submenu after the usual delay.
    ///     When `false`, selection is cleared and scrolling resets to the top.
    ///     When no item is enabled, nothing is selected.
    public func updateItems(_ items: [AlternativeMenuItem], highlightsFirstItem: Bool = false) {
        guard isPresented, dismissalTask == nil else {
            return
        }
        guard root.menuView.hasHeader || items.contains(where: { !$0.isSeparator }) else {
            dismiss()
            return
        }
        stopInteractionTimers()
        typingSelections.removeAll()
        trackingRowPress = false
        isOpeningMousePress = false
        // Keyboard navigation suppresses activation by click and scrolling
        // until the pointer moves, even if the items change in the meantime.
        if lastPointer != nil { lastPointer = mouseLocation() }
        closeSubmenus(after: root)
        keyEquivalentMatcher.updateItems(items, font: root.menuView.fontMetrics.menuFont)
        root.updateItems(items, highlightsFirstItem: highlightsFirstItem) { keyEquivalentMatcher.display(at: [$0]) }
        updateSubmenuForSelection(in: root, opensSubmenu: true)
    }

    /// Ends the current presentation immediately, without a dismissal animation.
    ///
    /// Cancels pending hover, scrolling, and confirmation tasks, removes event
    /// monitors, clears menu contents, and hides the root and all child windows.
    /// An action still waiting for its confirmation animation is not performed.
    ///
    /// Calls `onDismiss` synchronously after cleanup. That callback may present a
    /// new menu on this session, so the session is not necessarily hidden when this
    /// method returns. Calling this method while inactive has no effect.
    public func dismiss() {
        guard isPresented else {
            return
        }
        isPresented = false
        dismissalTask?.cancel()
        dismissalTask = nil
        eventMonitors.forEach(NSEvent.removeMonitor)
        eventMonitors.removeAll()
        stopInteractionTimers()
        typingSelections.removeAll()
        trackingRowPress = false
        isOpeningMousePress = false
        hoveredPanel = nil
        closeSubmenus(after: root)
        reusableSubmenuPanel = nil
        keyEquivalentMatcher.updateItems([])
        root.dismiss()
        onDismiss?()
    }
}

// MARK: - Submenus and Activation

private extension AlternativeMenuSession {
    func configureRoot() {
        root.onResignKey = { [weak self] in self?.dismiss() }
        configureMenuView(for: root)
    }

    func configureMenuView(for panel: AlternativeMenuPanel) {
        // While a preview is pending, NSMenu still routes keys to the parent
        // that scrolled out of view. Release it when the child opens.
        panel.menuView.deferDeselectionForPreview = { [weak self, weak panel] row in
            guard let self, let panel, pendingSubmenuTransition?.transition == .open(panel, row) else { return false }
            pendingSubmenuTransition?.clearsSelection = true
            return true
        }
        panel.menuView.onCancelMenu = { [weak self] in
            self?.animateDismissal()
        }
        panel.menuView.onSelectRow = { [weak self, weak panel] index, scroll in
            guard let self, let panel, isPresented, dismissalTask == nil, contains(panel) else {
                return
            }
            // Reselecting a visible row leaves its preview and keyboard focus
            // alone. An offscreen row has no anchor for an existing child.
            if let index, panel.selection == index, panel.menuView.rowScreenFrame(index) != nil {
                return
            }
            // A menu-level request for a section header only dismisses the tooltip.
            if !scroll, let index, case .sectionHeader = panel.items[index].kind {
                panel.toolTip.hideVisible(rowsMoved: false)
                return
            }
            stopInteractionTimers()
            closeSubmenus(after: panel)
            if scroll, let index {
                let previousFrame = panel.selection.flatMap { panel.menuView.rowScreenFrame($0) }
                let result = panel.menuView.revealAccessibilityRow(index, pointer: lastPointer)
                if result.tracksPointer, let pointer = lastPointer {
                    updateHover(in: panel, at: pointer, previous: nil, showsToolTip: !trackingRowPress)
                    return
                }
                // NSMenu preserves keyboard navigation when revealing a disabled
                // item. Other selections must remain visible across the scroll.
                if !panel.items[index].isEnabled {
                    guard result.moved, !panel.keepsSelectionOnScroll, let current = panel.selection,
                        previousFrame == nil || panel.menuView.rowScreenFrame(current) == nil else {
                        panel.toolTip.hideVisible(rowsMoved: result.moved)
                        return
                    }
                }
            }
            if panel.selection != index {
                panel.toolTip.hide(resetDelay: false)
            }
            panel.selectRow(index)
        }
        panel.menuView.onActivateRow = { [weak self, weak panel] index in
            guard let self, let panel else {
                return
            }
            stopInteractionTimers()
            activateRow(index, in: panel, modifiers: NSEvent.modifierFlags, source: .accessibility)
        }
    }

    /// Returns the chain index immediately after a parent; the root's first child is zero.
    func childIndex(after panel: AlternativeMenuPanel) -> Int {
        if panel === root {
            return 0
        }
        return submenus.firstIndex { $0.panel === panel }.map { $0 + 1 } ?? submenus.count
    }

    private func child(of panel: AlternativeMenuPanel) -> Submenu? {
        submenus.dropFirst(childIndex(after: panel)).first
    }

    /// Keeps ancestor selections visible, emphasizing only the menu receiving input.
    func emphasizeSelection(in activePanel: AlternativeMenuPanel) {
        self.activePanel = activePanel
        for panel in [root] + submenus.map(\.panel) {
            panel.menuView.isSelectionEmphasized = panel === activePanel
        }
    }

    /// Closes descendants deepest first, keeping the parent visible and clearing its expansion state.
    func closeSubmenus(after panel: AlternativeMenuPanel) {
        let index = childIndex(after: panel)
        while submenus.count > index {
            let child = submenus.removeLast().panel
            if hoveredPanel === child {
                hoveredPanel = nil
                stopEdgeScrolling()
            }
            child.dismiss()
            reusableSubmenuPanel = child
        }
        panel.menuView.setExpandedRow(nil)
        emphasizeSelection(in: panel)
    }

    /// Opens an enabled parent's nonempty submenu, or enters an already open child.
    ///
    /// Keyboard entry selects the first enabled item in a previewed child.
    /// The root window retains header editing and IME focus throughout navigation.
    func openSubmenu(
        of panel: AlternativeMenuPanel, row: Int, enteringFrom source: ActivationSource? = nil, previewAnchor: NSRect? = nil
    ) {
        if source == .keyboard { cancelSubmenuTransition() }
        let highlightsFirstItem = source != nil
        guard panel.items.indices.contains(row), panel.items[row].isEnabled,
            let menu = panel.items[row].submenu
        else {
            return
        }
        let childPanel: AlternativeMenuPanel
        let preview = child(of: panel)
        if let child = preview, child.parentRow == row {
            childPanel = child.panel
        } else {
            closeSubmenus(after: panel)
            guard menu.items.contains(where: { !$0.isSeparator }) else {
                // Keyboard entry de-emphasizes the parent even when its child has no visible rows.
                panel.menuView.isSelectionEmphasized = !highlightsFirstItem
                return
            }
            childPanel = reusableSubmenuPanel ?? AlternativeMenuPanel(
                minimumSymbolColumnWidth: panel.minimumSymbolColumnWidth,
                acceptsKeyboard: false
            )
            reusableSubmenuPanel = nil
            let path = submenus.map(\.parentRow) + [row]
            let preselect = highlightsFirstItem && source != .keyboard
            childPanel.menuView.fontMetrics = panel.menuView.fontMetrics
            childPanel.setItems(menu.items, highlightsFirstItem: preselect) { keyEquivalentMatcher.display(at: path + [$0]) }
            configureMenuView(for: childPanel)
            // A pending preview can scroll offscreen before it opens. NSMenu
            // uses the same fallback position as for direct keyboard entry.
            let rowFrame = panel.menuView.submenuAnchorFrame(row).map { current in
                previewAnchor.map(panel.convertToScreen) ?? current
            }
            childPanel.openSubmenu(beside: panel, rowFrame: rowFrame, prefersLeft: root.isRightToLeft)
            guard childPanel.isVisible else {
                return
            }
            panel.toolTip.hide()
            panel.menuView.setExpandedRow(row)
            submenus.append(Submenu(panel: childPanel, parentRow: row))
        }
        if let source {
            // Entering directly follows the same scroll steps past disabled
            // rows as entering a preview that is already on screen.
            let selectsFirst = childPanel.selection == nil && (source == .keyboard || preview?.parentRow == row)
            if selectsFirst { childPanel.moveSelection(by: 1) }
            // A keyboard move already knows whether the first enabled row
            // belonged to the opening page. Keep that decision for the child.
            panel.keepsSelectionOnScroll = source == .keyboard
            if !selectsFirst || source != .keyboard {
                childPanel.keepsSelectionOnScroll = source == .keyboard
            }
        }
        emphasizeSelection(in: highlightsFirstItem ? childPanel : panel)
        // Entering a visible preview starts the next preview delay. Opening
        // a child directly with the keyboard only reveals that one level.
        if highlightsFirstItem, preview?.parentRow == row {
            updateSubmenuForSelection(in: childPanel, opensSubmenu: true)
        }
    }

    enum ActivationSource {
        case pointer, keyboard, shortcut, accessibility
    }

    /// Confirms an action or enters a submenu for pointer, keyboard, and accessibility input.
    /// Activating an empty parent dismisses by pointer but leaves the menu open from the keyboard.
    func activateRow(_ index: Int, in panel: AlternativeMenuPanel, modifiers: NSEvent.ModifierFlags, source: ActivationSource) {
        guard isPresented, dismissalTask == nil, panel.items.indices.contains(index), panel.items[index].isEnabled else {
            return
        }
        // Confirming the current selection keeps its position, even offscreen.
        // A shortcut or accessibility press targets an item directly and reveals it.
        let revealsItem = source == .shortcut || source == .accessibility
        let shouldScroll = revealsItem && (panel.selection != index || panel.menuView.rowScreenFrame(index) == nil)
        panel.selectRow(index, scroll: shouldScroll)
        switch panel.items[index].kind {
        case .submenu(let menu, _):
            // Unlike an empty submenu, a separator-only submenu keeps its parent open on click.
            if menu.items.isEmpty, source == .pointer {
                dismiss()
            } else if source != .pointer || pendingSubmenuTransition?.transition != .open(panel, index) {
                // A click on the same parent keeps the original opening deadline.
                openSubmenu(of: panel, row: index, enteringFrom: source == .pointer ? nil : source)
            }
        case .action(_, let perform):
            emphasizeSelection(in: panel)
            animateDismissal(confirming: panel) { perform(modifiers) }
        case .sectionHeader, .separator:
            break
        }
    }

    /// Fades the whole chain, blinking the selection first only for action confirmation.
    /// Completion runs after `dismiss()` and its callback. External dismissal before
    /// the animation finishes cancels the pending completion.
    func animateDismissal(confirming panel: AlternativeMenuPanel? = nil, completion: @escaping @MainActor () -> Void = {}) {
        guard isPresented, dismissalTask == nil else {
            return
        }
        stopInteractionTimers()
        let panels = [root] + submenus.map(\.panel)
        panels.forEach { $0.toolTip.hide() }
        dismissalTask = (panel ?? root).animateDismissal(fading: panels, blinksSelection: panel != nil) { [weak self] in
            guard let self else {
                return
            }
            // Release keyboard focus before pasting or presenting another menu.
            dismiss()
            completion()
        }
    }

    /// A sibling normally closes the old child immediately. An offscreen
    /// preview can stay in place until the next child actually opens.
    func updateSubmenuForSelection(in panel: AlternativeMenuPanel, opensSubmenu: Bool, keepingPreview: Bool = false) {
        if !keepingPreview, let child = child(of: panel) {
            guard child.parentRow != panel.selection else {
                // A reselected parent can still be waiting for its deadline
                // even though the previous preview is already visible.
                if !opensSubmenu || pendingSubmenuTransition?.transition != .open(panel, child.parentRow) {
                    cancelSubmenuTransition()
                }
                return
            }
            closeSubmenus(after: panel)
        }
        if opensSubmenu, let row = panel.selection, panel.items[row].submenu != nil {
            scheduleSubmenuTransition(.open(panel, row), after: .milliseconds(200))
        } else {
            cancelSubmenuTransition()
        }
    }
}

// MARK: - Keyboard

extension AlternativeMenuSession {
    /// Routes keys to the active menu while respecting header editing and IME composition.
    ///
    /// Marked text takes precedence over all menu keys. Otherwise, unmodified Escape,
    /// unmodified keypad Clear, and Command-period dismiss the menu before the header's key policy runs.
    /// That policy may opt focused header controls into menu navigation and shortcuts;
    /// typing selection remains disabled whenever a header control has focus.
    ///
    /// - Returns: `true` when the local event monitor should consume the event.
    func handleKey(_ event: NSEvent) -> Bool {
        guard dismissalTask == nil else {
            return true
        }
        hoveredPanel?.toolTip.hide()
        if root.isHeaderControlFocused || root.hasMarkedText {
            typingSelections.removeAll()
        }
        // Leave candidate navigation and cancellation to the input method while composing.
        guard !root.hasMarkedText else {
            return false
        }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let key = event.charactersIgnoringModifiers
        let cancels = modifiers.isEmpty && (key == "\u{1b}" || event.specialKey == .clearLine)
        if cancels || (key == "." && modifiers == .command) {
            animateDismissal()
            return true
        }
        let handlesMenuKey = shouldHandleMenuKey?(event)
        let panel = activePanel
        let headerIsFocused = panel === root && root.isHeaderControlFocused
        let entersPreview = modifiers.isEmpty && event.specialKey == openingArrow && child(of: panel) != nil
        stopPointerTimers()
        guard handlesMenuKey ?? (!headerIsFocused || entersPreview) else {
            return false
        }
        let navigatesRows = modifiers.isEmpty && (event.specialKey == .upArrow || event.specialKey == .downArrow)
        let handlesKeyEquivalent = handlesMenuKey ?? !root.isHeaderControlFocused
        if !headerIsFocused {
            lastPointer = nil
        }
        if navigatesRows {
            return handleNavigationKey(event.specialKey, modifiers: modifiers, in: panel, isARepeat: event.isARepeat)
        }
        if modifiers.contains(.control), let arrow = controlArrow(for: event) {
            // NSMenu reserves these keys even without a submenu to enter or
            // leave. In that case a focused editor can still move its caret.
            let handled = handleNavigationKey(arrow, modifiers: modifiers, in: panel)
            return handled || !headerIsFocused
        }
        // Modified arrows still belong to the editor for text selection
        // and word movement when the header has focus.
        if !modifiers.isEmpty, !headerIsFocused, handleNavigationKey(event.specialKey, modifiers: modifiers, in: panel) {
            return true
        }
        if handlesKeyEquivalent, handleKeyEquivalent(event) {
            return true
        }
        // Without a matching shortcut NSMenu ends tracking immediately for
        // Control-Return, including with Shift. Keypad Enter still confirms.
        if key == "\r", modifiers.subtracting(.shift) == .control {
            dismiss()
            return true
        }
        let activatesWithSpace = key == " " && modifiers.isSubset(of: .shift)
            && !root.isHeaderControlFocused && !typingSelection.continuesSequence(with: event)
        // NSMenu also confirms when Control-M or Control-C generates
        // the same character as Return or keypad Enter.
        let character = event.characters
        if character == "\r" || character == "\u{3}" || activatesWithSpace {
            if let selection = panel.selection {
                lastPointer = nil
                activateRow(selection, in: panel, modifiers: modifiers, source: .keyboard)
            } else if root.isHeaderControlFocused {
                // With no selection in the active menu, NSMenu returns to
                // the editor even from a child with only disabled rows.
                cancelSubmenuTransition()
                closeSubmenus(after: root)
                root.selectRow(nil)
                return false
            } else {
                animateDismissal()
            }
            return true
        }
        if modifiers.isEmpty, handleNavigationKey(event.specialKey, modifiers: modifiers, in: panel) {
            return true
        }
        return handleUnmatchedKey(event, modifiers: modifiers, in: panel)
    }

    private var openingArrow: NSEvent.SpecialKey { root.isRightToLeft ? .leftArrow : .rightArrow }
    private var closingArrow: NSEvent.SpecialKey { root.isRightToLeft ? .rightArrow : .leftArrow }

    private func controlArrow(for event: NSEvent) -> NSEvent.SpecialKey? {
        switch event.characters {
        case "\u{e}", "\u{16}": .downArrow // Control-N, Control-V
        case "\u{10}": .upArrow // Control-P
        case "\u{6}": openingArrow // Control-F
        case "\u{2}": closingArrow // Control-B
        default: nil
        }
    }

    private func handleNavigationKey(
        _ key: NSEvent.SpecialKey?, modifiers: NSEvent.ModifierFlags, in panel: AlternativeMenuPanel, isARepeat: Bool = false
    ) -> Bool {
        let start = panel.selection
        let keepsSelectionOnScroll = panel.keepsSelectionOnScroll
        switch key {
        case openingArrow:
            // A pointer can enter a child without highlighting an enabled row.
            if panel !== root, panel.selection == nil {
                panel.moveSelection(by: 1)
                emphasizeSelection(in: panel)
                updateSubmenuForSelection(in: panel, opensSubmenu: true)
                return true
            }
            guard let selection = panel.selection, panel.items[selection].submenu != nil else {
                return false
            }
            // Entering a child suppresses parent scrolling until the pointer moves,
            // even when the header keeps keyboard focus.
            lastPointer = nil
            openSubmenu(of: panel, row: selection, enteringFrom: .keyboard)
            return true
        case closingArrow:
            if panel.selection != nil, !panel.menuView.isSelectionEmphasized {
                // Return from an empty or separator-only child without closing its parent.
                emphasizeSelection(in: panel)
                return true
            }
            guard let index = submenus.firstIndex(where: { $0.panel === panel }) else {
                return !root.isHeaderControlFocused && child(of: panel) != nil
            }
            cancelSubmenuTransition()
            closeSubmenus(after: index == 0 ? root : submenus[index - 1].panel)
            return true
        case .downArrow, .upArrow:
            let down = key == .downArrow
            if modifiers.contains(.command) {
                clearDeferredSelection()
                panel.moveToAdjacentGroup(down: down, from: start)
            } else if modifiers.contains(.option) {
                clearDeferredSelection()
                panel.moveToEdge(bottom: down)
            } else {
                let wrapping = modifiers.isEmpty && isVerticalArrowKeyNavigationLoopingEnabled
                panel.moveSelection(by: down ? 1 : -1, wrapping: wrapping, isARepeat: isARepeat)
            }
        case .pageUp, .pageDown:
            clearDeferredSelection()
            let down = key == .pageDown
            if let target = panel.menuView.scrollPage(down: down) {
                panel.selectRow(target, keepingSelectionOnScroll: true)
            } else {
                // NSMenu continues looking for an enabled row beyond the final page.
                panel.moveToEdge(bottom: down)
            }
        case .home, .end:
            clearDeferredSelection()
            panel.moveToEdge(bottom: key == .end)
        default:
            return false
        }
        // NSMenu keeps the typing sequence when moving within the same menu.
        lastPointer = nil
        // An arrow can clear the highlight without replacing the preview.
        if panel.selection != nil || (key != .upArrow && key != .downArrow) {
            // Once the parent has lost its highlight, selecting a sibling
            // leaves the preview alone. Returning to the parent restarts
            // its delay without moving the child already on screen.
            let keep = panel.menuView.expandedRow.map { parent in
                if start != parent { return true }
                return panel.selection != parent && !keepsSelectionOnScroll && pendingSubmenuTransition == nil
                    && panel.menuView.submenuAnchorFrame(parent) == nil
            } ?? false
            updateSubmenuForSelection(in: panel, opensSubmenu: true, keepingPreview: keep)
        }
        emphasizeSelection(in: panel)
        return true
    }

    private var typingSelection: AlternativeMenuTypingSelection {
        let path = submenus.prefix(childIndex(after: activePanel)).map(\.parentRow)
        if let selection = typingSelections[path] {
            return selection
        }
        let selection = AlternativeMenuTypingSelection()
        typingSelections[path] = selection
        return selection
    }

    /// Applies title matching or clears the current highlight without discarding the typed prefix.
    private func handleUnmatchedKey(
        _ event: NSEvent, modifiers: NSEvent.ModifierFlags, in panel: AlternativeMenuPanel
    ) -> Bool {
        guard !root.isHeaderControlFocused else {
            return false
        }
        let result = typingSelection.select(event, in: panel.items)
        // An unbound special key clears only the active level. A modified
        // symbol such as '+' also clears it. Punctuation such as '/' keeps it.
        let clearsSelection = if let key = event.specialKey {
            key != .leftArrow && key != .rightArrow
        } else if let character = event.charactersIgnoringModifiers?.first, !modifiers.isSubset(of: .shift) {
            character.isSymbol || character.isWhitespace || character == "\u{1b}"
        } else {
            false
        }
        if result.index != nil || (!result.handled && clearsSelection) {
            clearDeferredSelection()
            panel.selectRow(result.index, scroll: true, keepingSelectionOnScroll: true)
            updateSubmenuForSelection(in: panel, opensSubmenu: false)
            emphasizeSelection(in: panel)
        }
        return result.handled
    }

    /// Matches shortcuts across the entire menu, including unopened submenus.
    /// Matches in open menus use confirmation effects; other matches dismiss and run directly.
    /// A handled native match consumes the event even if it produces no action.
    private func handleKeyEquivalent(_ event: NSEvent) -> Bool {
        // performKeyEquivalent alone also matches movement keys. NSMenu
        // reserves those for navigation while the menu is open, but honors
        // explicit Return and Space shortcuts before confirming a selection.
        switch event.specialKey {
        case .upArrow, .downArrow, .leftArrow, .rightArrow, .home, .end, .pageUp, .pageDown:
            return false
        default:
            break
        }
        let result = keyEquivalentMatcher.match(event)
        guard result.handled else {
            return false
        }
        if let item = result.item, let path = result.path, case .action(_, let perform) = item.kind {
            let depth = path.count - 1
            if depth <= submenus.count, path.dropLast().elementsEqual(submenus.prefix(depth).map(\.parentRow)) {
                let panel = depth == 0 ? root : submenus[depth - 1].panel
                activateRow(path[depth], in: panel, modifiers: event.modifierFlags, source: .shortcut)
                return true
            }
            // Native shortcuts to unopened submenus dismiss without confirmation effects.
            dismiss()
            perform(event.modifierFlags)
        }
        return true
    }
}

// MARK: - Event Monitoring

private extension AlternativeMenuSession {
    /// Installs one local and one global monitor for the whole open chain.
    ///
    /// Only local keys received while the root is key are routed to the menu.
    /// Global monitoring observes pointer events, allowing outside clicks and
    /// drag releases to be tracked without intercepting other applications' keys.
    /// Wheel events over the header may continue to its controls according to policy.
    func startMonitoring() {
        let mouseDown: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        let pointerEvents: NSEvent.EventTypeMask = [mouseDown, .mouseMoved, .leftMouseDragged, .leftMouseUp]
        let local = NSEvent.addLocalMonitorForEvents(matching: [pointerEvents, .keyDown, .scrollWheel]) { [weak self] event in
            guard let self, isPresented else {
                return event
            }
            if dismissalTask != nil, let panel = event.window as? AlternativeMenuPanel, contains(panel) {
                return nil
            }
            switch event.type {
            case .keyDown:
                return root.isKeyWindow && handleKey(event) ? nil : event
            case .scrollWheel:
                guard let panel = event.window as? AlternativeMenuPanel, contains(panel) else {
                    return event
                }
                if passesScrollWheelToHeader, panel.menuView.isInHeader(at: event.locationInWindow) {
                    return event
                }
                guard lastPointer != nil else {
                    return nil
                }
                stopPointerTimers()
                if panel.scrollWheelByEvent(event) {
                    cancelSubmenuTransition()
                    closeSubmenus(after: panel)
                }
                return nil
            default:
                return handleMouse(event, isLocal: true) ? nil : event
            }
        }
        let global = NSEvent.addGlobalMonitorForEvents(matching: pointerEvents) { [weak self] event in
            guard let self, isPresented else {
                return
            }
            _ = handleMouse(event, isLocal: false)
        }
        eventMonitors.append(contentsOf: [local, global].compactMap { $0 })
    }

    func contains(_ panel: AlternativeMenuPanel) -> Bool {
        panel === root || submenus.contains { $0.panel === panel }
    }

    // MARK: - Pointer Tracking

    /// Hit-tests in screen coordinates, preferring the deepest child where windows overlap.
    func panel(at point: NSPoint) -> AlternativeMenuPanel? {
        submenus.last { $0.panel.frame.contains(point) }?.panel ?? (root.frame.contains(point) ? root : nil)
    }

    /// Tracks hovering and press-drag-release activation across all menu windows.
    ///
    /// Outside clicks dismiss and continue to their original destination. A global
    /// click during IME composition is left alone because it may target a candidate
    /// window owned by another process. The opening mouse-up alone does not activate a row.
    ///
    /// - Returns: Whether to consume the event when called by the local monitor.
    func handleMouse(_ event: NSEvent, isLocal: Bool) -> Bool {
        guard dismissalTask == nil else {
            return false
        }
        let point = event.window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
        let panel = panel(at: point)
        let startsAtOpeningPosition = isOpeningMousePress && !trackingRowPress
        switch event.type {
        case .mouseMoved, .leftMouseDragged:
            // Moving the pointer resumes tracking even at the opening
            // position, without ending an active title search.
            isOpeningMousePress = false
            let previous = lastPointer
            lastPointer = point
            updateHover(in: panel, at: point, previous: previous, showsToolTip: event.type == .mouseMoved)
            return trackingRowPress && event.type == .leftMouseDragged
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            isOpeningMousePress = false
            stopEdgeScrolling()
            hoveredPanel?.toolTip.hide()
            guard isLocal, let window = event.window as? AlternativeMenuPanel, contains(window), let panel else {
                cancelSubmenuTransition()
                // The input method's candidate window can be owned by another process.
                if isLocal || !root.hasMarkedText {
                    dismiss()
                }
                return false
            }
            if event.type == .leftMouseDown, let index = panel.rowIndex(at: point) {
                // NSMenu cancels a click on a stationary pointer after a key
                // press instead of activating the row left under the pointer.
                guard lastPointer != nil else {
                    animateDismissal()
                    return true
                }
                if pendingSubmenuTransition?.transition != .open(panel, index) {
                    cancelSubmenuTransition()
                }
                selectHoveredRow(index, in: panel)
                isOpeningMousePress = startsAtOpeningPosition
                if isOpeningMousePress {
                    updateSubmenuForSelection(in: panel, opensSubmenu: true)
                }
                trackingRowPress = true
                return true
            }
            cancelSubmenuTransition()
            if event.type == .leftMouseDown, panel.edgeScrollDirection(at: point) != 0 {
                lastPointer = point
                updateHover(in: panel, at: point, previous: nil, showsToolTip: false)
                return true
            }
            return false
        case .leftMouseUp:
            let ignoresRelease = isOpeningMousePress || lastPointer == nil
            isOpeningMousePress = false
            guard trackingRowPress else {
                return false
            }
            trackingRowPress = false
            if ignoresRelease {
                return true
            }
            if let panel, let index = panel.rowIndex(at: point) {
                activateRow(index, in: panel, modifiers: event.modifierFlags, source: .pointer)
            } else if panel == nil {
                dismiss()
            }
            return true
        default:
            return false
        }
    }

    func selectHoveredRow(_ index: Int?, in panel: AlternativeMenuPanel) {
        if let child = child(of: panel) {
            if child.parentRow != index {
                closeSubmenus(after: panel)
            } else {
                // Returning to a parent keeps its child open without a selected child row.
                if self.child(of: child.panel) != nil {
                    closeSubmenus(after: child.panel)
                }
                child.panel.selectRow(nil)
            }
        }
        panel.selectRow(index)
        emphasizeSelection(in: panel)
    }

    /// Updates selection, submenu delays, tooltips, and edge scrolling from actual pointer movement.
    /// Moving toward an open child temporarily preserves its parent selection; a nil
    /// previous point applies the current hit immediately after that grace period ends.
    func updateHover(in panel: AlternativeMenuPanel?, at point: NSPoint, previous: NSPoint?, showsToolTip: Bool) {
        if let index = submenus.firstIndex(where: { $0.panel === panel }) {
            submenus[index].hasBeenHovered = true
        }
        let index = panel?.rowIndex(at: point)
        if let previous, let parent = panel ?? hoveredPanel, let child = child(of: parent), child.parentRow != index,
            AlternativeMenuSubmenuGeometry.isMovingTowardSubmenu(
                from: previous,
                to: point,
                submenuFrame: child.panel.frame,
                opensLeft: child.panel.frame.minX < parent.frame.minX
            ) {
            scheduleSubmenuTransition(.aim, after: .milliseconds(500))
            return
        }

        if hoveredPanel !== panel {
            hoveredPanel?.toolTip.hide()
            stopEdgeScrolling()
            hoveredPanel = panel
        }
        guard let panel else {
            cancelSubmenuTransition()
            // Once entered, a submenu stays open when the pointer leaves the menu chain.
            let retainedPanel = submenus.last(where: \.hasBeenHovered)?.panel ?? root
            closeSubmenus(after: retainedPanel)
            retainedPanel.selectRow(nil)
            return
        }

        let overScrollEdge = panel.edgeScrollDirection(at: point) != 0
        applyHover(to: index, in: panel, showsToolTip: showsToolTip && !overScrollEdge)
        if overScrollEdge {
            startEdgeScrolling(in: panel)
        } else {
            stopEdgeScrolling()
        }
    }

    func applyHover(to index: Int?, in panel: AlternativeMenuPanel, showsToolTip: Bool) {
        selectHoveredRow(index, in: panel)
        updateSubmenuForSelection(in: panel, opensSubmenu: true)
        if showsToolTip {
            panel.updateToolTip(for: index)
        } else {
            panel.toolTip.hide()
        }
    }

    /// Keeps one pending submenu transition without restarting its delay for the same target.
    /// Revalidates the pointer or selected row before applying the transition.
    private func scheduleSubmenuTransition(_ transition: SubmenuTransition, after delay: Duration) {
        guard pendingSubmenuTransition?.transition != transition else {
            return
        }
        cancelSubmenuTransition()
        let scheduledAt = ContinuousClock.now
        // A delayed preview keeps the original position inside the parent
        // window, even if its rows scroll or the window grows in the meantime.
        let previewAnchor: NSRect? = if case let .open(panel, row) = transition {
            panel.menuView.submenuAnchorFrame(row).map(panel.convertFromScreen)
        } else {
            nil
        }
        let task = Task { [weak self] in
            // Count the time queued on the main actor toward the submenu opening delay.
            let start = transition == .aim ? ContinuousClock.now : scheduledAt
            try? await Task.sleep(until: start + delay, clock: .continuous)
            guard !Task.isCancelled, let self, isPresented else {
                return
            }
            finishSubmenuTransition()
            switch transition {
            case let .open(panel, row):
                if panel === activePanel, panel.selection == row || panel.selection == nil {
                    openSubmenu(of: panel, row: row, previewAnchor: previewAnchor)
                }
            case .aim:
                guard let lastPointer else { return }
                updateHover(in: panel(at: lastPointer), at: lastPointer, previous: nil, showsToolTip: !trackingRowPress)
            }
        }
        pendingSubmenuTransition = PendingSubmenuTransition(transition: transition, task: task)
    }

    // An explicit jump can reselect the same parent at a new position.
    // Discard the old preview and its anchor before the new search.
    func clearDeferredSelection() {
        if pendingSubmenuTransition?.clearsSelection == true { cancelSubmenuTransition() }
    }

    func cancelSubmenuTransition() {
        pendingSubmenuTransition?.task.cancel()
        finishSubmenuTransition()
    }

    func finishSubmenuTransition() {
        guard let pending = pendingSubmenuTransition else { return }
        pendingSubmenuTransition = nil
        if pending.clearsSelection, case let .open(panel, row) = pending.transition, panel.selection == row {
            panel.selectRow(nil)
        }
    }

    /// Stops edge scrolling and diagonal navigation grace while preserving a pending submenu opening.
    func stopPointerTimers() {
        stopEdgeScrolling()
        if pendingSubmenuTransition?.transition == .aim {
            cancelSubmenuTransition()
        }
    }

    func stopInteractionTimers() {
        cancelSubmenuTransition()
        stopEdgeScrolling()
    }

    /// Scrolls while the last tracked pointer position remains over a scroll arrow.
    /// Each tick recomputes availability because scrolling can also grow the popup.
    func startEdgeScrolling(in panel: AlternativeMenuPanel) {
        guard edgeScrollTask == nil else {
            return
        }
        edgeScrollTask = Task { [weak self, weak panel] in
            var firstTick = true
            while !Task.isCancelled, let self, let panel, let lastPointer {
                let direction = panel.edgeScrollDirection(at: lastPointer)
                let row = panel.menuView.scrollAtEdge(direction, at: lastPointer, firstTick: firstTick)
                guard panel.edgeScrollDirection(at: lastPointer) != 0 else {
                    edgeScrollTask = nil
                    applyHover(to: row, in: panel, showsToolTip: !trackingRowPress)
                    return
                }
                selectHoveredRow(row, in: panel)
                firstTick = false
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    func stopEdgeScrolling() {
        edgeScrollTask?.cancel()
        edgeScrollTask = nil
    }
}
