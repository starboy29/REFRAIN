import SwiftUI

// What plays when nobody sings: flat shapes that dance in formations. When the singing starts, each shape
// turns into a letter of the line. When it stops, the letters turn back into shapes.

/// An outline as a ring of evenly spread points, so that one can be turned into another.
enum Outline {
    static let points = 72

    /// Circle, square, triangle, star, hexagon and diamond, one unit from middle to edge. They start at the top.
    static let shapes: [[CGPoint]] = (0..<6).map { kind in
        (0..<points).map { number in
            let angle: Double = Double(number) / Double(points) * 2 * Double.pi - Double.pi / 2
            let far: Double = reach(kind, angle + Double.pi / 2)
            return CGPoint(x: cos(angle) * far, y: sin(angle) * far)
        }
    }

    /// How far the edge is from the middle. The angle is counted from the top.
    private static func reach(_ kind: Int, _ angle: Double) -> Double {
        func regular(_ corners: Double, _ turn: Double) -> Double {
            let step: Double = 2 * Double.pi / corners
            let spot: Double = (angle + turn + 4 * Double.pi).truncatingRemainder(dividingBy: step)
            return cos(step / 2) / cos(spot - step / 2)
        }
        switch kind {
        case 0: return 0.9
        case 1: return regular(4, Double.pi / 4) * 1.1
        case 2: return regular(3, 0) * 1.15
        case 3:
            let wide: Double = pow(abs(cos(angle)), 0.8)
            let tall: Double = pow(abs(sin(angle)), 0.8)
            return 1.25 * pow(wide + tall, -1.6)
        case 4: return regular(6, 0)
        default: return regular(4, 0) * 1.1
        }
    }

    /// Above zero when the points run the same way round as the shapes.
    static func area(_ ring: [CGPoint]) -> Double {
        var sum: Double = 0
        for index in ring.indices {
            let here = ring[index]
            let next = ring[(index + 1) % ring.count]
            sum += Double(here.x * next.y - next.x * here.y)
        }
        return sum / 2
    }

    static func middle(_ ring: [CGPoint]) -> CGPoint {
        var left = CGFloat.infinity
        var right = -CGFloat.infinity
        var top = CGFloat.infinity
        var bottom = -CGFloat.infinity
        for point in ring {
            left = min(left, point.x)
            right = max(right, point.x)
            top = min(top, point.y)
            bottom = max(bottom, point.y)
        }
        return CGPoint(x: (left + right) / 2, y: (top + bottom) / 2)
    }

    /// The rings of a letter, its outer edge first. The others are holes and dots.
    static func rings(of path: Path) -> [[CGPoint]] {
        var found: [[CGPoint]] = []
        var ring: [CGPoint] = []
        func finish() {
            if ring.count > 2 { found.append(even(ring)) }
            ring = []
        }
        path.forEach { element in
            let here = ring.last ?? .zero
            switch element {
            case .move(let to):
                finish()
                ring = [to]
            case .line(let to):
                ring.append(to)
            case .quadCurve(let to, let control):
                for step in 1...10 {
                    let t = CGFloat(step) / 10
                    let u = 1 - t
                    let a: CGFloat = u * u
                    let b: CGFloat = 2 * u * t
                    let c: CGFloat = t * t
                    let x: CGFloat = a * here.x + b * control.x + c * to.x
                    let y: CGFloat = a * here.y + b * control.y + c * to.y
                    ring.append(CGPoint(x: x, y: y))
                }
            case .curve(let to, let control1, let control2):
                for step in 1...10 {
                    let t = CGFloat(step) / 10
                    let u = 1 - t
                    let a: CGFloat = u * u * u
                    let b: CGFloat = 3 * u * u * t
                    let c: CGFloat = 3 * u * t * t
                    let d: CGFloat = t * t * t
                    let x: CGFloat = a * here.x + b * control1.x + c * control2.x + d * to.x
                    let y: CGFloat = a * here.y + b * control1.y + c * control2.y + d * to.y
                    ring.append(CGPoint(x: x, y: y))
                }
            case .closeSubpath:
                finish()
            }
        }
        finish()
        return found.sorted { abs(area($0)) > abs(area($1)) }
    }

    /// The same ring with evenly spread points, starting at the top.
    private static func even(_ ring: [CGPoint]) -> [CGPoint] {
        var lengths: [Double] = [0]
        for index in ring.indices {
            let here = ring[index]
            let next = ring[(index + 1) % ring.count]
            lengths.append(lengths[index] + Double(hypot(next.x - here.x, next.y - here.y)))
        }
        let total = lengths[ring.count]
        guard total > 0 else { return [CGPoint](repeating: ring[0], count: points) }
        var result: [CGPoint] = []
        var edge = 0
        for number in 0..<points {
            let wanted: Double = total * Double(number) / Double(points)
            while edge < ring.count - 1, lengths[edge + 1] < wanted { edge += 1 }
            let here = ring[edge]
            let next = ring[(edge + 1) % ring.count]
            let part = CGFloat((wanted - lengths[edge]) / max(lengths[edge + 1] - lengths[edge], 0.0001))
            result.append(CGPoint(x: here.x + (next.x - here.x) * part, y: here.y + (next.y - here.y) * part))
        }
        let centre = middle(result)
        var first = 0
        var best = Double.infinity
        for (index, point) in result.enumerated() {
            let off: Double = abs(atan2(Double(point.x - centre.x), Double(centre.y - point.y)))
            if off < best { best = off; first = index }
        }
        return Array(result[first...] + result[..<first])
    }
}

/// One dancing shape on the screen.
struct DancingShape {
    var x: Double
    var y: Double
    var half: Double
    var angle: Double
    /// The shape it was, the shape it becomes, and how far along it is.
    var old: Int
    var new: Int
    var part: Double

    /// Where the point with this number is.
    func point(_ number: Int) -> CGPoint {
        let a = Outline.shapes[old][number]
        let b = Outline.shapes[new][number]
        let px: Double = (Double(a.x) * (1 - part) + Double(b.x) * part) * half
        let py: Double = (Double(a.y) * (1 - part) + Double(b.y) * part) * half
        let c = cos(angle)
        let s = sin(angle)
        return CGPoint(x: x + px * c - py * s, y: y + px * s + py * c)
    }

    var path: Path {
        var path = Path()
        for number in 0..<Outline.points {
            if number == 0 { path.move(to: point(number)) } else { path.addLine(to: point(number)) }
        }
        path.closeSubpath()
        return path
    }

    /// Partly turned into a letter, whose rings are already in screen coordinates.
    func path(towards rings: [[CGPoint]], _ part: Double) -> Path {
        var path = Path()
        guard let edge = rings.first, edge.count == Outline.points else { return path }
        let q = CGFloat(part)
        let sameWay = Outline.area(edge) > 0
        // Both start at the top of the screen, however far the shape has turned. Otherwise it would wring itself.
        let turned = Int((-angle / (2 * Double.pi) * Double(Outline.points)).rounded()) % Outline.points
        for number in edge.indices {
            let along = turned + (sameWay ? number : -number) + 2 * Outline.points
            let from = point(along % Outline.points)
            let to = edge[number]
            let spot = CGPoint(x: from.x + (to.x - from.x) * q, y: from.y + (to.y - from.y) * q)
            if number == 0 { path.move(to: spot) } else { path.addLine(to: spot) }
        }
        path.closeSubpath()

        // Holes and dots grow out of their own middle in the second half.
        let grown = CGFloat(min(max((part - 0.45) / 0.55, 0), 1))
        guard grown > 0 else { return path }
        let home = Outline.middle(edge)
        let moveX = (CGFloat(x) - home.x) * (1 - q)
        let moveY = (CGFloat(y) - home.y) * (1 - q)
        for ring in rings.dropFirst() {
            let centre = Outline.middle(ring)
            for (number, point) in ring.enumerated() {
                let spotX: CGFloat = centre.x + (point.x - centre.x) * grown + moveX
                let spotY: CGFloat = centre.y + (point.y - centre.y) * grown + moveY
                let spot = CGPoint(x: spotX, y: spotY)
                if number == 0 { path.move(to: spot) } else { path.addLine(to: spot) }
            }
            path.closeSubpath()
        }
        return path
    }
}

/// Places the shapes. Every fourth beat they run to a new formation, and each one follows its own part of the sound.
struct ShapeStage {
    let size: CGSize
    let middle: Double
    let number: Int
    let bands: [Double]
    let clock: Double
    /// Which formation it is, and how far the shapes have come on their way to it.
    let turn: Int
    let part: Double
    let punch: Double
    let blast: Double
    let tension: Double

    private struct Spot {
        var x: Double
        var y: Double
        var size: Double = 1
        var angle: Double = 0
        var kind: Int
    }

    func shape(_ index: Int) -> DancingShape {
        let band: Double = bands.isEmpty ? 0 : bands[index % bands.count]
        let old = spot((turn + 5) % 6, index, band)
        let new = spot(turn % 6, index, band)
        func between(_ a: Double, _ b: Double) -> Double { a + (b - a) * part }
        let height = Double(size.height)
        // It swings out on the way, instead of moving in a straight line.
        let swing: Double = sin(part * Double.pi) * 0.07 * (index % 2 == 0 ? 1 : -1)
        let spread: Double = height * (1 + 0.1 * punch + 0.45 * blast) * (1 - 0.35 * tension)
        let base: Double = 0.3 / Double(max(number, 1)).squareRoot() * height
        let half: Double = base * between(old.size, new.size) * (0.7 + 0.6 * band) * (1 + 0.8 * punch)
        return DancingShape(x: Double(size.width) / 2 + (between(old.x, new.x) + swing) * spread,
                            y: height * middle + (between(old.y, new.y) - swing) * spread,
                            half: half, angle: between(old.angle, new.angle), old: old.kind, new: new.kind, part: part)
    }

    /// Measured in screen heights from the middle.
    private func spot(_ formation: Int, _ index: Int, _ band: Double) -> Spot {
        let i = Double(index)
        let n = Double(max(number, 1))
        let full: Double = 2 * Double.pi
        switch formation {
        case 0:         // a turning ring of triangles that points outwards
            let angle: Double = i / n * full + clock * 0.35
            let far: Double = 0.27 + 0.07 * band
            return Spot(x: cos(angle) * far * 1.5, y: sin(angle) * far, size: 0.85, angle: angle + Double.pi / 2, kind: 2)
        case 1:         // a checkerboard of squares and circles, its rows sliding against each other
            let columns: Double = (n * 2).squareRoot().rounded(.up)
            let rows: Double = (n / columns).rounded(.up)
            let row: Double = (i / columns).rounded(.down)
            let column: Double = i - row * columns
            let way: Double = Int(row) % 2 == 0 ? 1 : -1
            let filled: Double = min(columns, n - row * columns)          // the last row may be shorter
            let x: Double = (column - (filled - 1) / 2) * 1.25 / columns + way * sin(clock * 0.9) * 0.05
            let y: Double = (row - (rows - 1) / 2) * 0.58 / rows
            return Spot(x: x, y: y, angle: way * clock * 0.5, kind: Int(row + column) % 2)
        case 2:         // a snake of circles
            let along: Double = (i + 0.5) / n - 0.5
            let y: Double = sin(along * full * 1.5 + clock * 1.6) * 0.18
            return Spot(x: along * 1.35, y: y, size: 0.55 + 0.8 * band, kind: 0)
        case 3:         // stars in a sunflower spiral
            let angle: Double = i * 2.39996 + clock * 0.25
            let far: Double = 0.34 * ((i + 0.5) / n).squareRoot()
            return Spot(x: cos(angle) * far * 1.5, y: sin(angle) * far, size: 1.05, angle: -clock * 0.8, kind: 3)
        case 4:         // two rings that turn against each other
            let inside = index % 3 == 0
            let way: Double = inside ? -0.6 : 0.4
            let angle: Double = i / n * full + clock * way
            let far: Double = inside ? 0.12 : 0.3
            return Spot(x: cos(angle) * far * 1.5, y: sin(angle) * far, size: inside ? 0.8 : 0.95, angle: angle, kind: inside ? 4 : 5)
        default:        // columns that stretch with the sound
            let rows: Double = (n / 12).rounded(.up)
            let level: Double = Double(index / 12) - (rows - 1) / 2
            let column: Double = Double(index % 12) - 5.5
            return Spot(x: column * 0.11, y: level * (0.13 + 0.22 * band), size: 0.75, angle: 0, kind: 1)
        }
    }
}
