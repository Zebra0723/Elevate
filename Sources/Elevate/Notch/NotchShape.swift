import SwiftUI

/// The notch outline: the top corners curve outward so the shape melts into
/// the menu bar, and the bottom corners are rounded. Both radii animate.
///
/// The body of the notch is inset by `topRadius` on each side, so a shape of
/// width `w + 2 * topRadius` has a body exactly `w` wide. Corners are cubic
/// curves with circle-like handles, which reads softer than quadratic ones.
struct NotchShape: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    /// Handle length for a quarter circle drawn with one cubic curve.
    private static let k: CGFloat = 0.552

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set {
            topRadius = newValue.first
            bottomRadius = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let top = max(0, min(topRadius, rect.width / 4))
        let bottom = max(0, min(bottomRadius, (rect.width - 2 * top) / 2, rect.height - top))
        let k = Self.k
        let left = rect.minX + top
        let right = rect.maxX - top
        var path = Path()

        // Top-left flare, from the menu bar down into the left wall.
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addCurve(
            to: CGPoint(x: left, y: rect.minY + top),
            control1: CGPoint(x: rect.minX + top * k, y: rect.minY),
            control2: CGPoint(x: left, y: rect.minY + top * (1 - k))
        )
        path.addLine(to: CGPoint(x: left, y: rect.maxY - bottom))
        // Bottom-left corner.
        path.addCurve(
            to: CGPoint(x: left + bottom, y: rect.maxY),
            control1: CGPoint(x: left, y: rect.maxY - bottom * (1 - k)),
            control2: CGPoint(x: left + bottom * (1 - k), y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: right - bottom, y: rect.maxY))
        // Bottom-right corner.
        path.addCurve(
            to: CGPoint(x: right, y: rect.maxY - bottom),
            control1: CGPoint(x: right - bottom * (1 - k), y: rect.maxY),
            control2: CGPoint(x: right, y: rect.maxY - bottom * (1 - k))
        )
        path.addLine(to: CGPoint(x: right, y: rect.minY + top))
        // Top-right flare.
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control1: CGPoint(x: right, y: rect.minY + top * (1 - k)),
            control2: CGPoint(x: rect.maxX - top * k, y: rect.minY)
        )
        path.closeSubpath()
        return path
    }
}
