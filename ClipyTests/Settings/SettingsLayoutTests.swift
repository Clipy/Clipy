//
//  SettingsLayoutTests.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Clipy Project on 2027/01/02.
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import Combine
import CoreText
import Dependencies
import DependenciesTestSupport
import KeyHolder
import Sharing
import SwiftUI
import Testing
@testable import Clipy

@MainActor
@Suite(.serialized, .dependencies)
struct SettingsLayoutTests {
    private static let supportedLocales = AppLanguage.supportedLanguages.sorted()
    private static let expectedContentWidth: CGFloat = 500
    private static let expectedHorizontalPadding: CGFloat = 30
    private static let expectedHostedWidth: CGFloat = expectedContentWidth + expectedHorizontalPadding * 2
    private static let expectedMaxTitleWidth: CGFloat = expectedContentWidth * 0.4
    private static let contentMinX: CGFloat = expectedHorizontalPadding
    private static let contentMaxX: CGFloat = expectedHostedWidth - expectedHorizontalPadding
    private static let fieldUnitSpacing: CGFloat = 8
    private static let previewsFieldSpacing: CGFloat = 12
    private static let gridColumnSpacing: CGFloat = 8
    private static let subControlIndent: CGFloat = 20
    private static let maximumSingleLineTooltipGap: CGFloat = 60

    @Test
    func menuSettingsUnitsFitWithoutWrappingOrOverflow() async {
        #expect(!Self.supportedLocales.isEmpty)

        let window = makeWindow()
        defer { window.close() }

        let suiteName = "SettingsLayoutTests.menu.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer {
            window.contentView = nil
            defaults.removePersistentDomain(forName: suiteName)
        }

        var failures: [String] = []
        var report: [String] = []

        for localeID in Self.supportedLocales {
            defaults.removeObject(forKey: AppStorageKeys.searchSettingsViewCount.rawValue)
            autoreleasepool {
                defer { window.contentView = nil }
                withDependencies {
                    $0.defaultAppStorage = defaults
                } operation: {
                    let locale = Locale(identifier: localeID)
                    let isRTL = isRightToLeft(localeID)
                    let layoutDirection: LayoutDirection = isRTL ? .rightToLeft : .leftToRight

                    let itemsWidth = exactTextWidth(.Settings.items, locale: locale)
                    let charsWidth = exactTextWidth(.Settings.characters, locale: locale)
                    let pxWidth = exactTextWidth(.Settings.px, locale: locale)
                    let widthCaptionWidth = exactTextWidth(.Settings.width, locale: locale, textStyle: .caption1)
                    let heightCaptionWidth = exactTextWidth(.Settings.height, locale: locale, textStyle: .caption1)
                    let maxCharsWidth = exactTextWidth(.Settings.maximumCharacters, locale: locale)

                    let view = MenuSettingsView()
                        .environment(\.locale, locale)
                        .environment(\.layoutDirection, layoutDirection)

                    let host = render(view, in: window, layoutDirection: layoutDirection)
                    let controls = collectControls(in: host)
                    let textFields = controls.filter { $0.kind == .textField }
                    let steppers = controls.filter { $0.kind == .stepper }

                    #expect(textFields.count == 6, "Expected 6 text fields in MenuSettingsView for \(localeID)")
                    #expect(steppers.count == 6, "Expected 6 steppers in MenuSettingsView for \(localeID)")

                    for control in controls where control.frame.minX < Self.contentMinX || control.frame.maxX > Self.contentMaxX {
                        failures.append("\(localeID): \(control.kind) overflows content bounds [\(fmt(Self.contentMinX)), \(fmt(Self.contentMaxX))] with [\(fmt(control.frame.minX)), \(fmt(control.frame.maxX))]")
                    }

                    let rows = groupByRow(textFields: textFields, steppers: steppers)
                    #expect(rows.count == 5, "Expected 5 rows of number fields in MenuSettingsView for \(localeID)")
                    guard rows.count == 5 else { return }

                    let topLevel = rows[0].fields[0]
                    let folder = rows[1].fields[0]
                    let maxDisplay = rows[2].fields[0]
                    let tooltip = rows[3].fields[0]
                    let previewFields = isRTL
                        ? rows[4].fields.sorted { $0.textField.minX > $1.textField.minX }
                        : rows[4].fields.sorted { $0.textField.minX < $1.textField.minX }

                    #expect(previewFields.count == 2, "Expected 2 preview fields in MenuSettingsView for \(localeID)")
                    guard previewFields.count == 2 else { return }

                    let titleColumnWidth = isRTL
                        ? Self.contentMaxX - (topLevel.textField.maxX + Self.gridColumnSpacing)
                        : (topLevel.textField.minX - Self.gridColumnSpacing) - Self.contentMinX
                    if titleColumnWidth > Self.expectedMaxTitleWidth + 0.01 {
                        failures.append("\(localeID): title column width \(fmt(titleColumnWidth))pt exceeds maxTitleWidth \(fmt(Self.expectedMaxTitleWidth))pt")
                    }

                    let topAvail = availableUnitWidth(after: topLevel, nextField: nil, isRTL: isRTL)
                    let folderAvail = availableUnitWidth(after: folder, nextField: nil, isRTL: isRTL)
                    let dispAvail = availableUnitWidth(after: maxDisplay, nextField: nil, isRTL: isRTL)
                    let tipAvail = availableUnitWidth(after: tooltip, nextField: nil, isRTL: isRTL)
                    let px1Avail = availableUnitWidth(after: previewFields[0], nextField: previewFields[1], isRTL: isRTL)
                    let px2Avail = availableUnitWidth(after: previewFields[1], nextField: nil, isRTL: isRTL)
                    let inlineLabelAvail = inlineTooltipLabelAvailableWidth(topLevel: topLevel, tooltip: tooltip, isRTL: isRTL)
                    let tipGap = previewFields[0].textField.minY - tooltip.textField.maxY

                    report.append(
                        "\(localeID.padding(toLength: 7, withPad: " ", startingAt: 0)) \(isRTL ? "RTL" : "LTR") h=\(fmt(host.frame.height)) titleW=\(fmt(titleColumnWidth)) | "
                            + "items=\(fmt(itemsWidth))/\(fmt(topAvail))/\(fmt(folderAvail)) | disp=\(fmt(charsWidth))/\(fmt(dispAvail)) | "
                            + "tip=\(fmt(charsWidth))/\(fmt(tipAvail)) | px=\(fmt(pxWidth))/\(fmt(px1Avail)),\(fmt(px2Avail)) | "
                            + "capt=\(fmt(widthCaptionWidth)),\(fmt(heightCaptionWidth)) | tipGap=\(fmt(tipGap)) | lbl=\(fmt(maxCharsWidth))/\(inlineLabelAvail.map(fmt) ?? "stack")"
                    )

                    checkFit(localeID, "topLevel items", needed: itemsWidth, available: topAvail, into: &failures)
                    checkFit(localeID, "folder items", needed: itemsWidth, available: folderAvail, into: &failures)
                    checkFit(localeID, "maxDisplayed characters", needed: charsWidth, available: dispAvail, into: &failures)
                    checkFit(localeID, "tooltip characters", needed: charsWidth, available: tipAvail, into: &failures)
                    if let labelAvail = inlineLabelAvail {
                        checkFit(localeID, "tooltip maximumCharacters label", needed: maxCharsWidth, available: labelAvail, into: &failures)
                    }
                    if tipGap > Self.maximumSingleLineTooltipGap {
                        failures.append("\(localeID): tooltip row gap \(fmt(tipGap))pt exceeds single-line limit \(fmt(Self.maximumSingleLineTooltipGap))pt")
                    }
                    checkFit(localeID, "previews width px", needed: pxWidth, available: px1Avail, into: &failures)
                    checkFit(localeID, "previews height px", needed: pxWidth, available: px2Avail, into: &failures)
                    checkFit(localeID, "previews width caption", needed: widthCaptionWidth, available: 64, into: &failures)
                    checkFit(localeID, "previews height caption", needed: heightCaptionWidth, available: 64, into: &failures)
                }
            }
            await Task.yield()
        }

        print(report.joined(separator: "\n"))
        #expect(failures.isEmpty, Comment(rawValue: failures.joined(separator: "\n")))
    }

    @Test
    func allSettingsPanesControlsStayWithinContentBounds() async {
        let window = makeWindow()
        defer { window.close() }

        var failures: [String] = []
        let panes: [PaneSpec] = [
            PaneSpec(name: "General", expectedMinimumControls: 2) { loc, dir in AnyView(GeneralSettingsView().environment(\.locale, loc).environment(\.layoutDirection, dir)) },
            PaneSpec(name: "ClipboardType", expectedMinimumControls: 0) { loc, dir in AnyView(ClipboardTypeSettingsView().environment(\.locale, loc).environment(\.layoutDirection, dir)) },
            PaneSpec(name: "Shortcuts", expectedMinimumControls: 6) { loc, dir in AnyView(ShortcutSettingsView().environment(\.locale, loc).environment(\.layoutDirection, dir)) },
            PaneSpec(name: "Updates", expectedMinimumControls: 0) { loc, dir in AnyView(UpdateSettingsView().environment(\.locale, loc).environment(\.layoutDirection, dir)) },
            PaneSpec(name: "Beta", expectedMinimumControls: 0) { loc, dir in AnyView(BetaSettingsView().environment(\.locale, loc).environment(\.layoutDirection, dir)) }
        ]

        let suiteName = "SettingsLayoutTests.panes.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer {
            window.contentView = nil
            defaults.removePersistentDomain(forName: suiteName)
        }

        for pane in panes {
            for localeID in Self.supportedLocales {
                defaults.removeObject(forKey: AppStorageKeys.searchSettingsViewCount.rawValue)
                autoreleasepool {
                    defer { window.contentView = nil }
                    withDependencies {
                        $0.defaultAppStorage = defaults
                        $0.sparkle = stubSparkle()
                    } operation: {
                        let locale = Locale(identifier: localeID)
                        let isRTL = isRightToLeft(localeID)
                        let layoutDirection: LayoutDirection = isRTL ? .rightToLeft : .leftToRight
                        let itemsWidth = exactTextWidth(.Settings.items, locale: locale)

                        let host = render(pane.makeView(locale, layoutDirection), in: window, layoutDirection: layoutDirection)
                        let controls = collectControls(in: host)

                        #expect(
                            controls.count >= pane.expectedMinimumControls,
                            "Expected at least \(pane.expectedMinimumControls) controls in \(pane.name)/\(localeID), found \(controls.count)"
                        )

                        for control in controls where control.frame.minX < Self.contentMinX || control.frame.maxX > Self.contentMaxX {
                            failures.append("\(pane.name)/\(localeID): \(control.kind) overflows content bounds [\(fmt(Self.contentMinX)), \(fmt(Self.contentMaxX))] with [\(fmt(control.frame.minX)), \(fmt(control.frame.maxX))]")
                        }

                        if pane.name == "General" {
                            let rows = groupByRow(
                                textFields: controls.filter { $0.kind == .textField },
                                steppers: controls.filter { $0.kind == .stepper }
                            )
                            #expect(rows.count == 1, "Expected 1 number field row in General/\(localeID), found \(rows.count)")
                            if let field = rows.first?.fields.first {
                                let avail = availableUnitWidth(after: field, nextField: nil, isRTL: isRTL)
                                checkFit("\(pane.name)/\(localeID)", "historyLimit items", needed: itemsWidth, available: avail, into: &failures)
                                let titleColumnWidth = isRTL
                                    ? Self.contentMaxX - (field.textField.maxX + Self.gridColumnSpacing)
                                    : (field.textField.minX - Self.gridColumnSpacing) - Self.contentMinX
                                if titleColumnWidth > Self.expectedMaxTitleWidth + 0.01 {
                                    failures.append("\(pane.name)/\(localeID): title column width \(fmt(titleColumnWidth))pt exceeds maxTitleWidth \(fmt(Self.expectedMaxTitleWidth))pt")
                                }
                            }
                        }
                    }
                }
                await Task.yield()
            }
        }

        #expect(failures.isEmpty, Comment(rawValue: failures.joined(separator: "\n")))
    }

    private func isRightToLeft(_ localeID: String) -> Bool {
        Locale.Language(identifier: localeID).characterDirection == .rightToLeft
    }

    private func stubSparkle() -> Sparkle {
        Sparkle(
            configure: {},
            setAutomaticallyChecksForUpdates: { _ in },
            setUpdateCheckInterval: { _ in },
            automaticallyChecksForUpdates: { Just(false).eraseToAnyPublisher() },
            updateCheckInterval: { Just(86_400).eraseToAnyPublisher() },
            lastUpdateCheckDate: { Just(nil).eraseToAnyPublisher() },
            canCheckForUpdates: { Just(false).eraseToAnyPublisher() },
            checkForUpdates: { _ in }
        )
    }

    private func inlineTooltipLabelAvailableWidth(topLevel: NumberFieldPair, tooltip: NumberFieldPair, isRTL: Bool) -> CGFloat? {
        if isRTL {
            let indentEdge = topLevel.textField.maxX - Self.subControlIndent
            let gap = indentEdge - (tooltip.textField.maxX + Self.fieldUnitSpacing)
            return gap > 10 ? gap : nil
        }
        let indentEdge = topLevel.textField.minX + Self.subControlIndent
        let gap = (tooltip.textField.minX - Self.fieldUnitSpacing) - indentEdge
        return gap > 10 ? gap : nil
    }

    private func checkFit(_ context: String, _ label: String, needed: CGFloat, available: CGFloat, into failures: inout [String]) {
        if available + 0.01 < needed {
            failures.append("\(context): \(label) does not fit (need \(fmt(needed))pt, avail \(fmt(available))pt)")
        }
    }

    private func availableUnitWidth(after pair: NumberFieldPair, nextField: NumberFieldPair?, isRTL: Bool) -> CGFloat {
        if isRTL {
            let boundary = nextField.map { $0.textField.maxX + Self.previewsFieldSpacing } ?? Self.contentMinX
            return (pair.stepper.minX - Self.fieldUnitSpacing) - boundary
        }
        let boundary = nextField.map { $0.textField.minX - Self.previewsFieldSpacing } ?? Self.contentMaxX
        return boundary - (pair.stepper.maxX + Self.fieldUnitSpacing)
    }

    private func groupByRow(textFields: [ControlFrame], steppers: [ControlFrame]) -> [NumberFieldRow] {
        var pairs: [NumberFieldPair] = []
        var unusedSteppers = steppers
        for field in textFields {
            if let idx = unusedSteppers.indices.min(by: { lhs, rhs in
                abs(unusedSteppers[lhs].frame.midY - field.frame.midY) + abs(unusedSteppers[lhs].frame.midX - field.frame.midX) * 0.2
                    < abs(unusedSteppers[rhs].frame.midY - field.frame.midY) + abs(unusedSteppers[rhs].frame.midX - field.frame.midX) * 0.2
            }) {
                pairs.append(NumberFieldPair(textField: field.frame, stepper: unusedSteppers.remove(at: idx).frame))
            }
        }
        var rows: [[NumberFieldPair]] = []
        for pair in pairs.sorted(by: { $0.textField.minY < $1.textField.minY }) {
            if let last = rows.indices.last, abs(rows[last][0].textField.midY - pair.textField.midY) < 6 {
                rows[last].append(pair)
            } else {
                rows.append([pair])
            }
        }
        return rows.map { NumberFieldRow(fields: $0) }
    }

    private func collectControls(in host: NSView) -> [ControlFrame] {
        var result: [ControlFrame] = []
        func visit(_ view: NSView) {
            if let textField = view as? NSTextField, textField.isEditable {
                result.append(ControlFrame(kind: .textField, frame: view.convert(view.bounds, to: host)))
                return
            }
            if view is NSStepper {
                result.append(ControlFrame(kind: .stepper, frame: view.convert(view.bounds, to: host)))
                return
            }
            if view is RecordView {
                result.append(ControlFrame(kind: .shortcutRecorder, frame: view.convert(view.bounds, to: host)))
                return
            }
            if view is NSControl {
                result.append(ControlFrame(kind: .control, frame: view.convert(view.bounds, to: host)))
                return
            }
            for subview in view.subviews {
                visit(subview)
            }
        }
        visit(host)
        return result
    }

    private func exactTextWidth(_ resource: LocalizedStringResource, locale: Locale, textStyle: NSFont.TextStyle = .body) -> CGFloat {
        var localized = resource
        localized.locale = locale
        let string = String(localized: localized)
        let font = NSFont.preferredFont(forTextStyle: textStyle)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [.font: font]))
        return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 100, y: 100, width: Self.expectedHostedWidth, height: 100),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .aqua)
        window.isReleasedWhenClosed = false
        return window
    }

    private func render<V: View>(_ view: V, in window: NSWindow, layoutDirection: LayoutDirection) -> NSHostingView<V> {
        let host = NSHostingView(rootView: view)
        host.userInterfaceLayoutDirection = layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
        window.contentView = host
        let fittingHeight = max(host.fittingSize.height, 100)
        window.setContentSize(NSSize(width: Self.expectedHostedWidth, height: fittingHeight))
        host.frame = NSRect(x: 0, y: 0, width: Self.expectedHostedWidth, height: fittingHeight)
        host.needsLayout = true
        host.layoutSubtreeIfNeeded()
        return host
    }

    private func fmt(_ value: CGFloat) -> String {
        String(format: "%.2f", value)
    }
}

private enum ControlKind: String {
    case textField
    case stepper
    case shortcutRecorder
    case control
}

private struct ControlFrame {
    let kind: ControlKind
    let frame: CGRect
}

private struct NumberFieldPair {
    let textField: CGRect
    let stepper: CGRect
}

private struct NumberFieldRow {
    let fields: [NumberFieldPair]
}

private struct PaneSpec {
    let name: String
    let expectedMinimumControls: Int
    let makeView: (Locale, LayoutDirection) -> AnyView
}
