import SwiftUI

enum Palette {
    static let canvas = Color(red: 16 / 255, green: 17 / 255, blue: 16 / 255)
    static let panel = Color(red: 28 / 255, green: 31 / 255, blue: 27 / 255)
    static let lime = Color(red: 221 / 255, green: 246 / 255, blue: 106 / 255)
    static let coral = Color(red: 255 / 255, green: 146 / 255, blue: 122 / 255)
}

struct FolderShape: Shape {
    func path(in rect: CGRect) -> Path {
        let width = rect.width
        let height = rect.height
        let radius: CGFloat = 24
        let step: CGFloat = 19
        let shoulder = width * 0.48

        var path = Path()
        path.move(to: CGPoint(x: 0, y: radius))
        path.addQuadCurve(to: CGPoint(x: radius, y: 0), control: .zero)
        path.addLine(to: CGPoint(x: shoulder - 24, y: 0))
        path.addCurve(
            to: CGPoint(x: shoulder + 24, y: step),
            control1: CGPoint(x: shoulder, y: 0),
            control2: CGPoint(x: shoulder, y: step)
        )
        path.addLine(to: CGPoint(x: width - radius, y: step))
        path.addQuadCurve(
            to: CGPoint(x: width, y: step + radius),
            control: CGPoint(x: width, y: step)
        )
        path.addLine(to: CGPoint(x: width, y: height - radius))
        path.addQuadCurve(
            to: CGPoint(x: width - radius, y: height),
            control: CGPoint(x: width, y: height)
        )
        path.addLine(to: CGPoint(x: radius, y: height))
        path.addQuadCurve(to: CGPoint(x: 0, y: height - radius), control: CGPoint(x: 0, y: height))
        path.closeSubpath()
        return path
    }
}
