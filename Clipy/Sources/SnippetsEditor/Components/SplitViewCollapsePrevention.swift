//
//  SplitViewCollapsePrevention.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/14.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import SwiftUI

private struct SplitViewCollapsePrevention: NSViewControllerRepresentable {
    func makeNSViewController(context: Context) -> Controller {
        Controller()
    }

    func updateNSViewController(_ controller: Controller, context: Context) {
        controller.configure()
    }

    final class Controller: NSViewController {
        private weak var splitViewItem: NSSplitViewItem?
        private var collapseObservation: NSKeyValueObservation?
        private var resizeObservation: NSKeyValueObservation?

        override func loadView() {
            view = NSView()
        }

        override func viewDidAppear() {
            super.viewDidAppear()
            configure()
        }

        func configure() {
            var ancestor = view.superview
            while let view = ancestor {
                if let splitView = view as? NSSplitView,
                   let controller = splitView.delegate as? NSSplitViewController,
                   let item = controller.splitViewItems.first {
                    preventCollapse(of: item)
                    return
                }
                ancestor = view.superview
            }
        }

        private func preventCollapse(of item: NSSplitViewItem) {
            guard splitViewItem !== item else { return }
            collapseObservation?.invalidate()
            resizeObservation?.invalidate()
            splitViewItem = item

            collapseObservation = item.observe(\.canCollapse, options: [.new]) { item, change in
                guard change.newValue == true else { return }
                MainActor.assumeIsolated { item.canCollapse = false }
            }
            resizeObservation = item.observe(\.canCollapseFromWindowResize, options: [.new]) { item, change in
                guard change.newValue == true else { return }
                MainActor.assumeIsolated { item.canCollapseFromWindowResize = false }
            }
            item.canCollapse = false
            item.canCollapseFromWindowResize = false
        }
    }
}

extension View {
    func splitViewCollapseDisabled() -> some View {
        background {
            SplitViewCollapsePrevention()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
