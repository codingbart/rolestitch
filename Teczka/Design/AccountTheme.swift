import ClerkKitUI
import SwiftUI

extension ClerkTheme {
    static let roleStitch = ClerkTheme(
        colors: .init(
            primary: Palette.lime,
            switchTint: Palette.lime,
            background: Palette.canvas,
            input: Palette.panel,
            danger: Palette.coral,
            success: Palette.lime,
            foreground: .white,
            mutedForeground: .white.opacity(0.7),
            primaryForeground: Palette.canvas,
            inputForeground: .white,
            neutral: .white,
            ring: Palette.lime,
            muted: Palette.panel,
            secondaryButtonBackground: Palette.panel,
            secondaryButtonForeground: .white,
            shadow: .black,
            border: .white
        ),
        fonts: .init(title2: .title, headline: .headline, subheadline: .body, callout: .body),
        design: .init(borderRadius: 22)
    )
}
