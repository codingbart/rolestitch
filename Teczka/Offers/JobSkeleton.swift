import SwiftUI

struct JobSkeleton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false
    var featured = true
    var rows = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if featured {
                VStack(alignment: .leading, spacing: 14) {
                    Circle().frame(width: 44, height: 44)
                    bar(0.82, height: 28)
                    bar(0.5, height: 20)
                    bar(0.34)
                }
                .padding(22)
                .foregroundStyle(Palette.lime.opacity(0.14))
                .background(Palette.panel, in: FolderShape())
            }
            ForEach(0..<rows, id: \.self) { index in
                HStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: 13).frame(width: 42, height: 42)
                    VStack(alignment: .leading, spacing: 9) {
                        bar(index.isMultiple(of: 2) ? 0.8 : 0.65, height: 17)
                        bar(0.48)
                    }
                }
                .padding(.vertical, 5)
            }
        }
        .foregroundStyle(.white.opacity(0.14))
        .opacity(reduceMotion || pulse ? 1 : 0.55)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.85).repeatForever(), value: pulse)
        .onAppear { pulse = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading jobs")
    }

    private func bar(_ fraction: CGFloat, height: CGFloat = 13) -> some View {
        GeometryReader { proxy in
            Capsule().frame(width: proxy.size.width * fraction)
        }
        .frame(height: height)
    }
}
