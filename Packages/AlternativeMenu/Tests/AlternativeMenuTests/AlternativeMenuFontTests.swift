import AppKit
import Testing

@testable import AlternativeMenu

@MainActor
struct AlternativeMenuFontTests {
    @Test
    func appliesMenuFontToPlainAndUnstyledRunsAndScalesHeaders() {
        let menuFont = NSFont.menuFont(ofSize: 24)
        let metrics = AlternativeMenuStyle.FontMetrics(font: menuFont)
        let plain = AlternativeMenuRowData(item: .action("Title") { _ in }, verticalOffset: 0, metrics: metrics)
        let header = AlternativeMenuRowData(item: .sectionHeader("Header"), verticalOffset: 0, metrics: metrics)
        let title = NSMutableAttributedString(string: "1. Title")
        let digitFont = NSFont.monospacedDigitSystemFont(ofSize: 16, weight: .regular)
        title.addAttribute(.font, value: digitFont, range: NSRange(location: 0, length: 1))
        let item = AlternativeMenuItem.action(attributedTitle: title) { _ in }
        let row = AlternativeMenuRowData(item: item, verticalOffset: 0, metrics: metrics)
        guard case .attributed(let displayed) = row.title else {
            Issue.record("Expected an attributed menu title")
            return
        }

        #expect(plain.font == menuFont)
        #expect(plain.rowHeight > AlternativeMenuStyle.current.minimumRowHeight)
        #expect(header.font.pointSize > AlternativeMenuStyle.headerFont.pointSize)
        #expect(header.font.pointSize < menuFont.pointSize)
        #expect(displayed.attribute(.font, at: 0, effectiveRange: nil) as? NSFont == digitFont)
        #expect(displayed.attribute(.font, at: 3, effectiveRange: nil) as? NSFont == menuFont)
        #expect(title.attribute(.font, at: 3, effectiveRange: nil) == nil)
    }

    @Test(arguments: [(CGFloat(10), CGFloat(19)), (11, 22), (12, 22)], [false, true])
    func usesNativeSmallRowHeightForPlacement(_ sample: (pointSize: CGFloat, height: CGFloat), leadingSeparator: Bool) {
        guard #available(macOS 26, *) else { return }
        // NSMenu applies compact heights and hides leading separators only when presented.
        let view = AlternativeMenuView(header: nil)
        view.fontMetrics = .init(font: .menuFont(ofSize: sample.pointSize))
        let item = AlternativeMenuItem.action("Sample") { _ in }
        view.setRows(leadingSeparator ? [.separator, item] : [item], selectedIndex: nil)
        #expect(view.firstRowHeight == sample.height)
    }

    @Test(arguments: [CGFloat(18), 20, 22, 24, 28, 32])
    func matchesNativeMenuHeightForEnlargedTitlesAndHeaders(size: CGFloat) {
        let font = NSFont.menuFont(ofSize: size)
        let menu = NSMenu()
        menu.font = font
        menu.addItem(.sectionHeader(title: "Section"))
        menu.addItem(withTitle: "Bookmarks", action: nil, keyEquivalent: "")
        let view = AlternativeMenuView(header: nil)
        view.fontMetrics = .init(font: font)
        view.setRows([.sectionHeader("Section"), .action("Bookmarks") { _ in }], selectedIndex: nil)
        #expect(view.preferredHeight == menu.size.height)
    }

    @Test(arguments: [(CGFloat(10), CGFloat(19)), (12, 22), (18, 27), (24, 34), (32, 44)])
    func matchesMeasuredHeightsForNumberedMenuTitles(_ sample: (pointSize: CGFloat, height: CGFloat)) {
        guard #available(macOS 26, *) else { return }
        let font = NSFont.menuFont(ofSize: sample.pointSize)
        let title = NSMutableAttributedString(string: "1. Title")
        let digits = NSFont.monospacedDigitSystemFont(ofSize: sample.pointSize, weight: .regular)
        title.addAttribute(.font, value: digits, range: NSRange(location: 0, length: 1))
        let row = AlternativeMenuRowData(item: .action(attributedTitle: title) { _ in }, verticalOffset: 0, metrics: .init(font: font))
        #expect(row.rowHeight == sample.height)
    }
}
