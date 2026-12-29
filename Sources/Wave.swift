import CoreGraphics

// Shared artwork in a 100 by 100 coordinate space with a top-left origin.
enum Wave {
    static func path(in rect: CGRect, swell: CGFloat = 0) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 3, y: 68))
        path.addCurve(to: CGPoint(x: 91, y: 31 + swell),
            control1: CGPoint(x: 35, y: 68), control2: CGPoint(x: 41, y: 0 + swell))
        path.addCurve(to: CGPoint(x: 96, y: 70),
            control1: CGPoint(x: 52, y: 22 + swell), control2: CGPoint(x: 56, y: 77))
        path.addCurve(to: CGPoint(x: 43, y: 63),
            control1: CGPoint(x: 75, y: 89), control2: CGPoint(x: 54, y: 78))
        path.addQuadCurve(to: CGPoint(x: 3, y: 68), control: CGPoint(x: 23, y: 82))
        path.closeSubpath()
        var transform = CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / 100, y: rect.height / 100)
        return path.copy(using: &transform)!
    }
}
