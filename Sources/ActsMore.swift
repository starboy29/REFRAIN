import SwiftUI

// More things a word can do: wavering air, embers, twinkling, a storm, a shot, wind, copies without end, gold, a crown, and two halves that meet.
// Everything is drawn in the letter's own size, standing on the line, like the acts in Acts.swift.

extension WallPainter {
    private static let ember = Color(red: 1, green: 0.45, blue: 0.15)

    // Every word of this kind has its own vivid colours, whatever the colours of the song. A faint dark edge keeps them readable on any ground.
    static let fireColors: [Color] = [Color(red: 1, green: 0.85, blue: 0.35), Color(red: 1, green: 0.5, blue: 0.1), Color(red: 0.9, green: 0.2, blue: 0.1)]
    static let emberColors: [Color] = [Color(red: 1, green: 0.8, blue: 0.4), Color(red: 1, green: 0.5, blue: 0.2), Color(red: 0.85, green: 0.25, blue: 0.15)]
    static let starColors: [Color] = [Color(red: 0.75, green: 0.88, blue: 1), Color(red: 0.35, green: 0.6, blue: 1), Color(red: 0.25, green: 0.35, blue: 0.9)]
    static let stormColors: [Color] = [Color(red: 0.6, green: 0.75, blue: 1), Color(red: 0.3, green: 0.45, blue: 0.9)]
    static let shotColors: [Color] = [Color(red: 1, green: 0.6, blue: 0.35), Color(red: 0.9, green: 0.15, blue: 0.2)]
    static let windColors: [Color] = [Color(red: 0.6, green: 1, blue: 0.85), Color(red: 0.1, green: 0.75, blue: 0.7)]
    static let slowColors: [Color] = [Color(red: 0.8, green: 0.7, blue: 1), Color(red: 0.5, green: 0.35, blue: 0.9)]
    static let loopColors: [Color] = [Color(red: 0.65, green: 0.75, blue: 1), Color(red: 0.4, green: 0.4, blue: 0.95)]
    static let hushColors: [Color] = [Color(red: 0.75, green: 0.9, blue: 1), Color(red: 0.35, green: 0.65, blue: 0.85)]
    static let kingColors: [Color] = [Color(red: 1, green: 0.93, blue: 0.55), Color(red: 0.95, green: 0.7, blue: 0.15)]
    static let joinColors: [Color] = [Color(red: 1, green: 0.7, blue: 0.8), Color(red: 1, green: 0.3, blue: 0.55)]

    static func tint(_ colors: [Color], _ height: Double) -> GraphicsContext.Shading {
        .linearGradient(Gradient(colors: colors), startPoint: CGPoint(x: 0, y: -height), endPoint: CGPoint(x: 0, y: 0))
    }

    /// Fills a letter with the colours of its word.
    func inkLetter(_ path: Path, _ colors: [Color], _ height: Double, _ opacity: Double, _ canvas: GraphicsContext) {
        var spot = canvas
        spot.opacity = opacity
        spot.stroke(path, with: .color(Color.black.opacity(0.28)), style: StrokeStyle(lineWidth: CGFloat(height * 0.035), lineJoin: .round))
        spot.fill(path, with: Self.tint(colors, height))
    }

    /// A spot inside the letter, different for each round of an effect. Nil if none was found quickly.
    private func within(_ path: Path, seed: Int, round: Int, _ half: Double, _ height: Double) -> CGPoint? {
        for attempt in 0..<8 {
            let x: Double = half * 2 * chance(seed * 8 + attempt, round + 301)
            let y: Double = -height * chance(seed * 8 + attempt, round + 302)
            let point = CGPoint(x: x, y: y)
            if path.contains(point) { return point }
        }
        return nil
    }

    /// A soft halo around a letter, made of wide faint outlines.
    private func halo(_ path: Path, _ color: Color, strength: Double, _ height: Double, _ canvas: GraphicsContext) {
        var spot = canvas
        spot.opacity = strength
        for ring in 1...6 {
            let wide: Double = height * 0.5 * pow(Double(ring) / 6, 1.6)
            spot.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: CGFloat(wide), lineCap: .round, lineJoin: .round))
        }
    }

    private func dot(_ x: Double, _ y: Double, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    // MARK: Hot air

    /// The letter wavers in slices, more towards the top, with a warm glow under it.
    func actHaze(_ path: Path, _ mark: LetterMark, age: Double, _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        let begun: Double = smooth(age / 0.6)
        halo(path, Self.ember, strength: opacity * 0.07 * begun * (0.8 + 0.2 * sin(age * 2.1)), height, canvas)
        var edge = canvas
        edge.opacity = opacity * 0.5
        edge.stroke(path, with: .color(Color.black.opacity(0.28)), style: StrokeStyle(lineWidth: CGFloat(height * 0.035), lineJoin: .round))
        let slices = 16
        let step: Double = height * 1.1 / Double(slices)
        for number in 0..<slices {
            let top: Double = -height * 1.05 + step * Double(number)
            let up: Double = 1 - Double(number) / Double(slices)
            let amount: Double = height * (0.012 + 0.04 * up) * begun
            let along: Double = top / height * 4 + age * 3.1 + mark.left * 0.02
            let shift: Double = sin(along) * amount + sin(top / height * 9 - age * 5.2) * amount * 0.35
            var slice = canvas
            slice.opacity = opacity
            slice.clip(to: Path(CGRect(x: -height * 2, y: top, width: height * 5, height: step + 0.5)))
            slice.translateBy(x: CGFloat(shift), y: 0)
            slice.fill(path, with: Self.tint(Self.fireColors, height))
        }
    }

    // MARK: Embers

    /// The letter stays still and a few sparks lift off it.
    func actEmbers(_ path: Path, _ mark: LetterMark, age: Double, _ half: Double, _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        let begun: Double = smooth(age / 0.5)
        halo(path, Self.ember, strength: opacity * 0.06 * begun * (0.8 + 0.2 * sin(age * 3.3)), height, canvas)
        inkLetter(path, Self.emberColors, height, opacity, canvas)
        for number in 0..<5 {
            let seed: Int = mark.place * 5 + number
            let flow: Double = age * (0.55 + 0.2 * chance(seed, 311)) + chance(seed, 312)
            let part: Double = flow - flow.rounded(.down)
            guard let start = within(path, seed: seed, round: Int(flow.rounded(.down)), half, height) else { continue }
            let x: Double = Double(start.x) + sin(part * 9 + Double(number)) * height * 0.05
            let y: Double = Double(start.y) - part * height * (0.5 + 0.4 * chance(seed, 314))
            let fade: Double = pow(1 - part, 1.4) * min(part / 0.08, 1)
            var spark = canvas
            spark.opacity = opacity * fade * begun
            let size: Double = height * (0.012 + 0.012 * chance(seed, 313))
            spark.fill(dot(x, y, size), with: .color(Color(red: 1, green: 0.7 - 0.5 * part, blue: 0.3 - 0.2 * part)))
        }
    }

    // MARK: Stars

    /// Small points of light open and close on the letter.
    func actTwinkle(_ path: Path, _ mark: LetterMark, age: Double, _ half: Double, _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        halo(path, Color(red: 0.7, green: 0.8, blue: 1), strength: opacity * 0.05, height, canvas)
        inkLetter(path, Self.starColors, height, opacity, canvas)
        for number in 0..<3 {
            let seed: Int = mark.place * 3 + number
            let phase: Double = age * (1.4 + 1.6 * chance(seed, 321)) + chance(seed, 322) * 6
            let glint: Double = pow(max(0, sin(phase)), 6)
            guard glint > 0.02, let spot = within(path, seed: seed, round: Int((phase / Double.pi).rounded(.down)), half, height) else { continue }
            let radius: Double = height * (0.05 + 0.1 * glint)
            var star = Path()
            for corner in 0..<8 {
                let angle: Double = Double(corner) * Double.pi / 4 - Double.pi / 2
                let far: Double = corner % 2 == 0 ? radius : radius * 0.2
                let point = CGPoint(x: Double(spot.x) + cos(angle) * far, y: Double(spot.y) + sin(angle) * far)
                if corner == 0 { star.move(to: point) } else { star.addLine(to: point) }
            }
            star.closeSubpath()
            var light = canvas
            light.opacity = opacity * glint
            light.fill(star, with: .color(.white))
        }
    }

    // MARK: Storm

    private func bump(_ value: Double, _ middle: Double, _ wide: Double) -> Double {
        let far: Double = (value - middle) / wide
        return exp(-far * far)
    }

    /// The word sits dim. Two quick flickers light it up and a bolt shows for an instant. Never faster than two flashes a second.
    func actStorm(_ path: Path, _ mark: LetterMark, age: Double, _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        let round: Double = age.truncatingRemainder(dividingBy: 2.8)
        let flash: Double = max(bump(round, 0.9, 0.03), 0.75 * bump(round, 1.03, 0.03), 0.4 * bump(round, 1.2, 0.05))
        let frame: Int = Int(age * 60)
        let shakeX: Double = (chance(frame, mark.place + 330) - 0.5) * height * 0.04 * flash
        let shakeY: Double = (chance(frame, mark.place + 340) - 0.5) * height * 0.025 * flash
        var dim = canvas
        dim.opacity = opacity * (0.62 + 0.38 * flash)
        dim.translateBy(x: CGFloat(shakeX), y: CGFloat(shakeY))
        dim.fill(path, with: Self.tint(Self.stormColors, height))
        if flash > 0.02 {
            var lit = dim
            lit.opacity = opacity * flash
            lit.fill(path, with: .color(.white))
        }
        guard mark.isLast, flash > 0.05 else { return }
        let which: Int = Int(age / 2.8)
        var x: Double = -mark.left + mark.long * (0.2 + 0.6 * chance(which, 350))
        var bolt = Path()
        bolt.move(to: CGPoint(x: x, y: -height * 1.5))
        for step in 1...7 {
            x += (chance(which * 10 + step, 351) - 0.5) * height * 0.5
            bolt.addLine(to: CGPoint(x: x, y: -height * 1.5 + height * 1.7 * Double(step) / 7))
        }
        var light = canvas
        light.opacity = opacity * flash * 0.35
        light.stroke(bolt, with: .color(Color(red: 0.6, green: 0.72, blue: 1)), lineWidth: CGFloat(height * 0.08))
        light.opacity = opacity * flash
        light.stroke(bolt, with: .color(.white), lineWidth: CGFloat(height * 0.025))
    }

    // MARK: Shot

    /// A hole is punched through the word, cracks run out from it, and the word takes the hit.
    func actImpact(_ path: Path, _ mark: LetterMark, age: Double, _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        let since: Double = age - 0.9
        let isHit: Bool = since > 0
        let kick: Double = isHit ? -height * 0.1 * exp(-9 * since) * cos(since * 38) : 0
        let hitX: Double = -mark.left + mark.long * (0.35 + 0.3 * chance(mark.of, 351))
        let hitY: Double = -height * 0.45
        var spot = canvas
        spot.opacity = opacity
        spot.translateBy(x: CGFloat(kick), y: 0)
        spot.drawLayer { layer in
            layer.fill(path, with: Self.tint(Self.shotColors, height))
            guard isHit else { return }
            layer.blendMode = .destinationOut
            layer.fill(dot(hitX, hitY, height * 0.07), with: .color(.black))
            var cracks = Path()
            for ray in 0..<8 {
                let base: Double = Double(ray) / 8 * 2 * Double.pi + chance(ray, 352) * 0.5
                let length: Double = height * (0.15 + 0.3 * chance(ray, 353))
                cracks.move(to: CGPoint(x: hitX, y: hitY))
                for step in 1...4 {
                    let angle: Double = base + (chance(ray * 7 + step, 354) - 0.5) * 0.35
                    let far: Double = length * Double(step) / 4
                    cracks.addLine(to: CGPoint(x: hitX + cos(angle) * far, y: hitY + sin(angle) * far))
                }
            }
            layer.stroke(cracks, with: .color(.black), lineWidth: CGFloat(height * 0.014))
        }
        guard mark.isLast, since > 0, since < 0.35 else { return }
        var ring = canvas
        ring.opacity = opacity * 0.7 * (1 - since / 0.35)
        ring.stroke(dot(hitX, hitY, height * 0.1 + since * height * 1.5), with: .color(.white), lineWidth: CGFloat(height * 0.025))
    }

    // MARK: Wind

    /// The letter leans into the wind and sheds small pieces that drift off the same way.
    func actBlown(_ path: Path, _ mark: LetterMark, age: Double, _ half: Double, _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        let strength: Double = smooth(age / 1.2) * (0.75 + 0.25 * sin(age * 1.3))
        var lean = canvas
        lean.opacity = opacity
        lean.concatenate(CGAffineTransform(a: 1, b: 0, c: CGFloat(-0.24 * strength), d: 1, tx: CGFloat(height * 0.03 * strength), ty: 0))
        lean.fill(path, with: Self.tint(Self.windColors, height))
        guard strength > 0.1 else { return }
        for number in 0..<3 {
            let seed: Int = mark.place * 3 + number
            let flow: Double = age * (0.9 + 0.5 * chance(seed, 361)) + chance(seed, 362)
            let part: Double = flow - flow.rounded(.down)
            guard let start = within(path, seed: seed, round: Int(flow.rounded(.down)), half, height) else { continue }
            let x: Double = Double(start.x) + part * height * (0.8 + 0.8 * chance(seed, 363)) * strength
            let y: Double = Double(start.y) + sin(part * 8 + Double(seed)) * height * 0.02
            let size: Double = height * (0.02 + 0.02 * chance(seed, 364))
            var bit = canvas
            bit.opacity = opacity * (1 - part)
            bit.translateBy(x: CGFloat(x), y: CGFloat(y))
            bit.rotate(by: .radians(part * 6))
            bit.fill(Path(CGRect(x: -size / 2, y: -size / 2, width: size, height: size * 0.7)), with: .color(Color(red: 0.3, green: 0.85, blue: 0.75)))
        }
    }

    // MARK: Without end

    /// Copies of the whole word grow out from its middle and fade, again and again. The letter itself is drawn by the caller.
    func actLoop(_ path: Path, _ mark: LetterMark, age: Double, _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        let centerX: Double = -mark.left + mark.long / 2
        let centerY: Double = -height / 2
        let begun: Double = smooth(age / 0.5)
        for number in 0..<4 {
            let phase: Double = (age * 0.3 + Double(number) / 4).truncatingRemainder(dividingBy: 1)
            let size: Double = 1 + phase * 0.32
            var copy = canvas
            copy.translateBy(x: CGFloat(centerX), y: CGFloat(centerY))
            copy.scaleBy(x: CGFloat(size), y: CGFloat(size))
            copy.translateBy(x: CGFloat(-centerX), y: CGFloat(-centerY))
            copy.opacity = opacity * 0.32 * pow(1 - phase, 2) * begun
            copy.fill(path, with: Self.tint(Self.loopColors, height))
        }
        inkLetter(path, Self.loopColors, height, opacity, canvas)
    }

    /// The word of a slow, quiet or joined kind: only its colours.
    func actHue(_ path: Path, _ act: WordAct, _ height: Double, _ opacity: Double, _ canvas: GraphicsContext) {
        switch act {
        case .slowmo: inkLetter(path, Self.slowColors, height, opacity, canvas)
        case .hush: inkLetter(path, Self.hushColors, height, opacity, canvas)
        default: inkLetter(path, Self.joinColors, height, opacity, canvas)
        }
    }

    // MARK: Gold

    /// Gold with a highlight that sweeps over it, and a few coins that fall away from the word.
    func actGleam(_ path: Path, _ mark: LetterMark, age: Double, _ half: Double, _ height: Double, _ opacity: Double, _ canvas: GraphicsContext) {
        let colors: [Color] = [Color(red: 0.99, green: 0.9, blue: 0.45), Color(red: 0.92, green: 0.66, blue: 0.14), Color(red: 0.6, green: 0.4, blue: 0.05)]
        var gold = canvas
        gold.opacity = opacity
        gold.stroke(path, with: .color(Color.black.opacity(0.28)), style: StrokeStyle(lineWidth: CGFloat(height * 0.035), lineJoin: .round))
        gold.fill(path, with: .linearGradient(Gradient(colors: colors), startPoint: CGPoint(x: 0, y: -height), endPoint: CGPoint(x: 0, y: 0)))
        shine(path, mark, age: age, half, height, gold)
        guard mark.isLast else { return }
        let round: Double = age.truncatingRemainder(dividingBy: 3)
        let which: Int = Int(age / 3)
        for number in 0..<6 {
            let life: Double = round - (0.7 + 0.15 * Double(number))
            guard life > 0 else { continue }
            let x: Double = -mark.left + mark.long * (0.1 + 0.8 * chance(number + which * 7, 371))
            let y: Double = -height * 0.1 - height * 0.35 * life + height * 1.6 * life * life
            guard y < height * 2.2 else { continue }
            var coin = canvas
            coin.opacity = opacity
            coin.translateBy(x: CGFloat(x), y: CGFloat(y))
            coin.scaleBy(x: CGFloat(abs(cos(life * 6 + Double(number))) * 0.8 + 0.2), y: 1)
            let face = dot(0, 0, height * 0.06)
            coin.fill(face, with: .color(Color(red: 0.89, green: 0.71, blue: 0.27)))
            coin.stroke(face, with: .color(Color(red: 1, green: 0.95, blue: 0.7)), lineWidth: CGFloat(height * 0.012))
        }
    }

    // MARK: Crown

    /// A gold edge on the letters, and a small crown over the middle of the word.
    func actCrown(_ path: Path, _ mark: LetterMark, age: Double, _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        let gold = Color(red: 0.7, green: 0.48, blue: 0.08)
        var spot = canvas
        spot.opacity = opacity
        spot.stroke(path, with: .color(gold), style: StrokeStyle(lineWidth: CGFloat(height * 0.06), lineJoin: .round))
        spot.fill(path, with: Self.tint(Self.kingColors, height))
        guard mark.place == mark.of / 2 else { return }
        let unit: Double = height / 80
        let x: Double = -mark.left + mark.long / 2
        let y: Double = -height * 1.32 + sin(age * 1.4) * height * 0.04
        var shape = Path()
        let points: [(Double, Double)] = [(-30, 14), (-34, -14), (-16, -2), (0, -22), (16, -2), (34, -14), (30, 14)]
        for (number, point) in points.enumerated() {
            let corner = CGPoint(x: x + point.0 * unit, y: y + point.1 * unit)
            if number == 0 { shape.move(to: corner) } else { shape.addLine(to: corner) }
        }
        shape.closeSubpath()
        var crown = canvas
        crown.opacity = opacity * smooth((age - 0.3) / 0.5)
        let colors: [Color] = [Color(red: 0.97, green: 0.88, blue: 0.54), Color(red: 0.73, green: 0.54, blue: 0.13)]
        crown.fill(shape, with: .linearGradient(Gradient(colors: colors), startPoint: CGPoint(x: x, y: y - 22 * unit), endPoint: CGPoint(x: x, y: y + 14 * unit)))
        for tip in [(-34.0, -17.0), (0.0, -25.0), (34.0, -17.0)] {
            crown.fill(dot(x + tip.0 * unit, y + tip.1 * unit, 3.4 * unit), with: .color(Color(red: 1, green: 0.95, blue: 0.71)))
        }
    }

    // MARK: Two halves

    /// Where the two halves of the word meet, a thin line and a ring show for a moment.
    func actJoin(_ mark: LetterMark, age: Double, _ height: Double, _ opacity: Double, _ canvas: GraphicsContext) {
        let since: Double = age - 1.0
        guard mark.isLast, since > 0, since < 0.5 else { return }
        let fade: Double = 1 - since / 0.5
        let x: Double = -mark.left + mark.long / 2
        var seam = canvas
        seam.opacity = opacity * 0.8 * fade
        seam.fill(Path(CGRect(x: x - 1, y: -height * 1.05, width: 2, height: height * 1.1)), with: .color(.white))
        seam.opacity = opacity * 0.5 * fade
        seam.stroke(dot(x, -height / 2, height * 0.12 + since * height * 1.4), with: .color(.white), lineWidth: CGFloat(height * 0.02))
    }
}
