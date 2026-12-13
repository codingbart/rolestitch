import ClerkKitUI
import SwiftUI

extension ClerkTheme {
    static let roleStitch = theme(page: Palette.canvas, surface: Palette.panel)

    // Clerk draws the profile as rows in `background` on a `muted` page.
    // Swap the two so it reads like the rest of the app: panel rows on canvas.
    static let roleStitchProfile = theme(page: Palette.panel, surface: Palette.canvas)

    private static func theme(page: Color, surface: Color) -> ClerkTheme {
        ClerkTheme(
            colors: .init(
                primary: Palette.lime,
                switchTint: Palette.lime,
                background: page,
                input: surface,
                danger: Palette.coral,
                success: Palette.lime,
                foreground: .white,
                mutedForeground: .white.opacity(0.7),
                primaryForeground: Palette.canvas,
                inputForeground: .white,
                neutral: .white,
                ring: Palette.lime,
                muted: surface,
                secondaryButtonBackground: surface,
                secondaryButtonForeground: .white,
                shadow: .black,
                border: .white
            ),
            fonts: .init(title2: .title, headline: .headline, subheadline: .body, callout: .body),
            design: .init(borderRadius: 22)
        )
    }
}
