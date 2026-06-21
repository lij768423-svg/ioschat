import SwiftUI
import UIKit

/// Adaptive monochrome gray — `dark` luminance in dark mode, `light` in light mode.
private func mono(dark: Double, light: Double) -> Color {
    Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: dark, alpha: 1)
            : UIColor(white: light, alpha: 1)
    })
}


/// Hermes theme tokens. Monochrome black/white surface; a trace of warm amber is kept
/// only as the Hermes focus accent (the assistant `sparkles` mark). The user's voice is a
/// crisp white bubble with dark text.
struct HermesTheme: Sendable {
    let palette: Palette
    let type: TypeScale
    let radius: Radius
    let spacing: Spacing

    static let system = HermesTheme(
        palette: .init(
            background: Color(.systemBackground),
            secondaryBackground: Color(.secondarySystemBackground),
            tertiaryBackground: Color(.tertiarySystemBackground),
            primary: mono(dark: 0.93, light: 0.12),
            onPrimary: .white,
            textPrimary: Color(.label),
            textSecondary: Color(.secondaryLabel),
            textTertiary: Color(.tertiaryLabel),
            divider: Color(.separator),
            accent: mono(dark: 0.78, light: 0.32),
            userBubble: mono(dark: 0.22, light: 0.93),
            onUserBubble: Color(.label),
            assistantBubble: Color(.secondarySystemBackground),
            assistantBubbleBorder: Color.primary.opacity(0.08),
            accentSoft: mono(dark: 0.18, light: 0.90)
        ),
        type: .init(),
        radius: .init(),
        spacing: .init()
    )

    struct Palette: Sendable {
        let background: Color
        let secondaryBackground: Color
        let tertiaryBackground: Color
        let primary: Color
        let onPrimary: Color
        let textPrimary: Color
        let textSecondary: Color
        let textTertiary: Color
        let divider: Color
        /// Neutral focus color for icons / selected state / actionable text (label-colored).
        let accent: Color
        /// User message bubble fill — crisp white-on-dark (uses `.label` so it inverts in light mode).
        let userBubble: Color
        /// Text drawn on top of the user bubble (inverse of `userBubble`).
        let onUserBubble: Color
        let assistantBubble: Color
        /// Hairline border around the assistant card.
        let assistantBubbleBorder: Color
        /// Soft fill behind the "copied" confirmation state.
        let accentSoft: Color
    }

    struct TypeScale: Sendable {
        let title = Font.title2.weight(.semibold)
        let heading = Font.headline
        let body = Font.body
        let secondaryBody = Font.subheadline
        let caption = Font.caption
        let mono = Font.system(.body, design: .monospaced)
    }

    struct Radius: Sendable {
        let small: CGFloat = 8
        let medium: CGFloat = 14
        let large: CGFloat = 22
    }

    struct Spacing: Sendable {
        let xs: CGFloat = 4
        let s: CGFloat = 8
        let m: CGFloat = 12
        let l: CGFloat = 16
        let xl: CGFloat = 24
    }
}
