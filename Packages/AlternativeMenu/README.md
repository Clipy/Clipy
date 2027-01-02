# AlternativeMenu

A Swift package for macOS popups with the familiar appearance and interaction
of a native menu. Build menus with actions, submenus, section headers, and
separators, and add your own SwiftUI header.

## Why AlternativeMenu?

Embedding a text field in `NSMenu` can provide search, but we encountered a
limitation: users could not switch IMEs or keyboard input sources while the
menu was open. AlternativeMenu uses a custom popup so users can switch input
sources and continue typing without closing the menu.

## Requirements

- macOS 14 or later
- Xcode 26 or later

## Basic usage

Create an `AlternativeMenuSession` on the main actor and retain it while the
menu is in use. Build the items and call `present(menu:)` to open the menu at
the pointer. Actions run on the main actor after the menu closes.

```swift
import AlternativeMenu

@MainActor
final class ClipboardMenu {
    private let session = AlternativeMenuSession()

    func show(canPaste: Bool) {
        session.present(
            menu: .init(
                items: [
                    .sectionHeader("Clipboard"),
                    .action("Copy", keyEquivalent: "c") { _ in print("Copy") },
                    .action("Paste", isEnabled: canPaste, keyEquivalent: "v") { _ in
                        print("Paste")
                    },
                    .separator,
                    .submenu("Format", menu: .init(items: [
                        .action("Plain Text") { _ in print("Plain Text") },
                        .action("Rich Text") { _ in print("Rich Text") }
                    ]))
                ]
            )
        )
    }
}
```

Items can also include an `image`, `toolTip`, or `attributedTitle`. Action shortcuts use
Command by default; specify `keyEquivalentModifierMask` for other modifiers.

Pass `at:` to choose a screen position or `highlightsFirstItem: true` to select
the first enabled item when opening. If that item has a submenu, it opens after
the same short delay as when moving to it with the Up or Down arrow key.
For a menu opened on mouse-down, pass
the triggering event as `event:` to support dragging into an item to select it.
Releasing without dragging keeps the menu open. A first click without any
pointer movement after opening highlights the row. A second click activates it.

After keyboard navigation, the menu ignores wheel events until the pointer
moves. Clicking a row before moving the pointer dismisses the menu without
running an action.

Use `isVisible` to check whether the menu is open and `dismiss()` to close it.

When a header control doesn't have focus, type part of a title to select an
item. Space continues the title while the system's typing sequence is active.
Shift–Escape ends the sequence without moving the highlight. Space activates
the selection once the sequence ends or times out. Return activates it
immediately. With no selection, a confirmation key closes the menu unless
a header control has focus, in which case the control receives the key.
Control–M and Control–C also confirm when they generate the Return and
keypad Enter characters, respectively. Control–Return and Control–Shift–Return
dismiss the menu without activating the selection. Explicit shortcuts take
precedence over these confirmation defaults.

Option–Up and Option–Down go to the first and last enabled items.
Command–Up and Command–Down move between groups divided by separators.
Control–N and Control–V move down and Control–P moves up.
Control–F enters a submenu and Control–B returns to its parent.
With a focused header, these bindings require opting in via `shouldHandleMenuKey`.
While the menu is open, navigation keys take priority over item shortcuts.

Set `session.isVerticalArrowKeyNavigationLoopingEnabled = true` to let Up on the first enabled item
select the last, and Down on the last select the first. Holding an arrow key
stops at the edge until the user releases and presses it again.

Use `AlternativeMenu(items: items, font: .menuFont(ofSize: 18))` to change
the font for menu rows, submenus, and subsequent item updates. Section headers
and shortcuts scale with the menu. Explicit fonts in attributed titles are
preserved. Style a custom SwiftUI header separately.

## Custom headers and updates

Provide a SwiftUI view when creating the session. `headerHeight` includes any
padding supplied by your view. Multiple views share this height in a vertical
stack. An empty header still reserves the full height.

```swift
import AlternativeMenu
import SwiftUI

@MainActor
func makeMenuWithHeader() -> AlternativeMenuSession {
    AlternativeMenuSession(headerHeight: 40) {
        Text("Choose a format")
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
    }
}
```

For search or other dynamic content, your app builds the new items and calls
`updateItems(_:)` while the menu is open.

```swift
session.updateItems([
    .action("Plain Text") { _ in print("Plain Text") },
    .action("Rich Text", isEnabled: false) { _ in }
])
```

Use SwiftUI's focus management for controls in the header. By default, the
focused control receives root menu keys. When a submenu is visible, the opening
arrow (Right in a left-to-right layout) enters it. Use `shouldHandleMenuKey`
to choose which events the menu may handle while the header has focus.

## Compatibility

AlternativeMenu implements a subset of `NSMenu` behavior. Some native appearance
details use private AppKit APIs and may vary across macOS releases.
