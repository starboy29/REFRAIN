import SwiftUI

/// Bends shapes as if they were seen through moving water, like "turbulent displace" in After Effects.
/// The outlines themselves move, so edges stay sharp. Only the background of the Words look uses it.
struct Turbulence {
    /// How far points move, in the units of the shapes.
    var amount: Double
    /// How closely the ripples follow each other.
    var grain: Double
    var time: Double

    func moved(_ x: Double, _ y: Double) -> CGPoint {
        let u: Double = x * grain
        let v: Double = y * grain
        let wideX: Double = sin(v * 1.9 + time * 1.1 + 1.4 * sin(u * 1.3 - time * 0.7))
        let fineX: Double = sin(v * 4.7 - time * 1.6 + u * 2.1)
        let wideY: Double = sin(u * 1.7 - time + 1.4 * sin(v * 1.6 + time * 0.6))
        let fineY: Double = sin(u * 4.3 + time * 1.5 - v * 1.9)
        let stepX: Double = (wideX + 0.5 * fineX) * amount
        let stepY: Double = (wideY + 0.5 * fineY) * amount
        return CGPoint(x: x + stepX, y: y + stepY)
    }

    private func moved(_ point: CGPoint) -> CGPoint { moved(Double(point.x), Double(point.y)) }

    /// Straight edges have no points in between to bend, so they are cut into pieces on the way.
    func bent(_ path: Path) -> Path {
        guard amount > 0.01 else { return path }
        let longest: Double = 0.16 / max(grain, 0.0001)
        var result = Path()
        var here = CGPoint.zero
        var first = CGPoint.zero
        func line(to end: CGPoint) {
            let wide = Double(end.x - here.x)
            let tall = Double(end.y - here.y)
            let length: Double = (wide * wide + tall * tall).squareRoot()
            let pieces: Int = min(max(Int((length / longest).rounded(.up)), 1), 48)
            for piece in 1...pieces {
                let part: Double = Double(piece) / Double(pieces)
                result.addLine(to: moved(Double(here.x) + wide * part, Double(here.y) + tall * part))
            }
            here = end
        }
        path.forEach { element in
            switch element {
            case .move(let to):
                result.move(to: moved(to))
                here = to
                first = to
            case .line(let to):
                line(to: to)
            case .quadCurve(let to, let control):
                result.addQuadCurve(to: moved(to), control: moved(control))
                here = to
            case .curve(let to, let control1, let control2):
                result.addCurve(to: moved(to), control1: moved(control1), control2: moved(control2))
                here = to
            case .closeSubpath:
                line(to: first)
                result.closeSubpath()
            }
        }
        return result
    }
}
