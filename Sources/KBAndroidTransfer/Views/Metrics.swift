import CoreGraphics

/// Spacing scale for the whole app, on a 4-pt grid. Views use these, never raw numbers.
enum Metrics {
    static let edge: CGFloat = 12
    static let tabSpacing: CGFloat = 4
    static let tabStripVertical: CGFloat = 8
    static let tabHorizontal: CGFloat = 12
    static let tabVertical: CGFloat = 4
    static let barVertical: CGFloat = 8
    static let crumbSpacing: CGFloat = 4
    static let crumbHorizontal: CGFloat = 8
    static let crumbVertical: CGFloat = 4
    static let fileIcon: CGFloat = 16
    static let appIcon: CGFloat = 96
    static let installSymbol: CGFloat = 48
    static let cardPadding: CGFloat = 32
    static let cardSpacing: CGFloat = 12
    static let cardCorner: CGFloat = 24
    static let cardTextWidth: CGFloat = 380
    static let sheetPadding: CGFloat = 20
    static let sheetSpacing: CGFloat = 12
    static let sheetWidth: CGFloat = 420
}
