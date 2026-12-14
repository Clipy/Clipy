//
//  SnippetsEditorWindowController.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Econa77 on 2016/05/18.
//
//  Copyright © 2015-2026 Clipy Project.
//

import Cocoa
import SwiftUI

final class SnippetsEditorWindowController: NSWindowController {
    // MARK: - Initialize
    init(frameAutosaveName: NSWindow.FrameAutosaveName = "SnippetEditorWindow") {
        let minimumContentSize = SnippetsEditor.minimumContentSize
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: minimumContentSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        let hostingController = NSHostingController(rootView: SnippetsEditor())
        hostingController.sizingOptions = [.minSize]
        window.title = String(localized: .SnippetsEditor.snippetsEditor)
        window.isReleasedWhenClosed = false
        window.contentMinSize = minimumContentSize
        window.contentViewController = hostingController
        window.setContentSize(minimumContentSize)
        window.center()
        window.setFrameUsingName(frameAutosaveName)
        super.init(window: window)
        windowFrameAutosaveName = frameAutosaveName
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Window Life Cycle
    override func showWindow(_ sender: Any?) {
        super.showWindow(sender)
        window?.toolbar?.displayMode = .iconAndLabel
    }
}
