import SwiftUI

/// Neutral tints for tappable shapes that are not glass. Every clickable control
/// shows a fill at rest, so it reads as a control without using the accent colour.
enum Tint {
    static let rest = Color.primary.opacity(0.06)
    static let pressed = Color.primary.opacity(0.14)
    static let selectedFallback = Color.primary.opacity(0.12)
}

/// Liquid Glass on macOS 26 and later; a quiet material or fill on macOS 14–15.
/// Every glass surface in the app goes through these, so the fallback stays in one place.
extension View {
    /// Background of a storage tab: glass when selected, a faint neutral fill otherwise.
    @ViewBuilder
    func tabBackground(isSelected: Bool) -> some View {
        if isSelected {
            if #available(macOS 26, *) {
                glassEffect(.regular.interactive(), in: .capsule)
            } else {
                background(Tint.selectedFallback, in: Capsule())
            }
        } else {
            background(Tint.rest, in: Capsule())
        }
    }

    /// A floating card: the waiting screen and the drop hint.
    @ViewBuilder
    func glassCard(cornerRadius: CGFloat) -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }
}

/// Lets neighbouring glass shapes blend into each other on macOS 26; a plain stack before that.
struct GlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
    }
}
