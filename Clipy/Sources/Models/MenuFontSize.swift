import AppKit

enum MenuFontSize: Int, CaseIterable {
    case system = 0
    case pt10 = 10
    case pt11 = 11
    case pt12 = 12
    case pt13 = 13
    case pt14 = 14
    case pt15 = 15
    case pt16 = 16
    case pt18 = 18
    case pt20 = 20
    case pt22 = 22
    case pt24 = 24
    case pt28 = 28
    case pt32 = 32

    var font: NSFont? {
        self == .system ? nil : NSFont.menuFont(ofSize: CGFloat(rawValue))
    }
}
