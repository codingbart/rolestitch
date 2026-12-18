import SwiftUI

/// Pulsing placeholder lines shown while text content is on its way.
struct SkeletonLines: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false
    let label: String
    var widths: [CGFloat] = [1, 0.94, 0.98, 0.72]

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            ForEach(widths.indices, id: \.self) { index in
                GeometryReader { proxy in
                    Capsule().frame(width: proxy.size.width * widths[index])
                }
                .frame(height: 13)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(.white.opacity(0.14))
        .opacity(reduceMotion || pulse ? 1 : 0.55)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.85).repeatForever(), value: pulse)
        .onAppear { pulse = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}

/// A status line for AI work in progress, with a gently animated symbol.
struct WorkingLabel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let title: String

    var body: some View {
        Label(title, systemImage: "sparkles")
            .symbolEffect(.pulse, isActive: !reduceMotion)
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.updatesFrequently)
    }
}

/// The app's main call to action: a full-width lime capsule.
struct PrimaryActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .foregroundStyle(Palette.canvas)
            .background(Palette.lime, in: Capsule())
            .opacity(configuration.isPressed ? 0.75 : isEnabled ? 1 : 0.45)
            .contentShape(Capsule())
    }
}

extension ButtonStyle where Self == PrimaryActionStyle {
    static var primaryAction: PrimaryActionStyle { PrimaryActionStyle() }
}

extension View {
    /// Gives a system list the same canvas as the app's custom screens.
    func roleStitchList() -> some View {
        scrollContentBackground(.hidden).background(Palette.canvas.ignoresSafeArea())
    }
}
