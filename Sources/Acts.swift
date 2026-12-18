import SwiftUI

// What a letter needs besides being moved: trails, streaks, a glow, copies, or breaking into pieces.

extension WallPainter {
    /// Fills a letter the way its word asks for. The canvas is already in the letter's own size, standing on the line.
    /// - Parameters:
    ///   - half: half the letter's width, and height: how tall it is, both in the letter's own size
    ///   - age: seconds since the letter came to rest
    func perform(_ path: Path, _ mark: LetterMark?, age: Double, half: Double, height: Double,
                 _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        var main = canvas
        main.opacity = opacity
        guard moving, age > 0, let mark, let act = mark.act else {
            main.fill(path, with: .color(color))
            return
        }
        switch act {
        case .haunt:
            trail(path, act, mark, age: age, steps: 5, lag: 0.17, share: 0.6, height, color, opacity, canvas)
        case .run:
            trail(path, act, mark, age: age, steps: 7, lag: 0.026, share: 0.4, height, color, opacity, canvas)
        case .echo:
            copies(path, age: age, height, color, opacity, canvas)
        case .love:
            glow(path, age: age, height, color, opacity, canvas)
        case .fly:
            trail(path, act, mark, age: age, steps: 4, lag: 0.13, share: 0.35, height, color, opacity, canvas)
        case .burn:
            scorch(path, mark, age: age, half, height, color, opacity, canvas)
            return
        case .haze:
            actHaze(path, mark, age: age, height, color, opacity, canvas)
            return
        case .embers:
            actEmbers(path, mark, age: age, half, height, color, opacity, canvas)
            return
        case .twinkle:
            actTwinkle(path, mark, age: age, half, height, color, opacity, canvas)
            return
        case .storm:
            actStorm(path, mark, age: age, height, color, opacity, canvas)
            return
        case .impact:
            actImpact(path, mark, age: age, height, color, opacity, canvas)
            return
        case .blown:
            actBlown(path, mark, age: age, half, height, color, opacity, canvas)
            return
        case .slowmo:
            trail(path, act, mark, age: age, steps: 2, lag: 0.45, share: 0.2, height, Color(red: 0.6, green: 0.45, blue: 0.95), opacity, canvas)
            actHue(path, act, height, opacity, canvas)
            return
        case .hush:
            actHue(path, act, height, opacity, canvas)
            return
        case .loop:
            actLoop(path, mark, age: age, height, color, opacity, canvas)
            return
        case .gleam:
            actGleam(path, mark, age: age, half, height, opacity, canvas)
            return
        case .crown:
            actCrown(path, mark, age: age, height, color, opacity, canvas)
            return
        case .join:
            actJoin(mark, age: age, height, opacity, canvas)
            actHue(path, act, height, opacity, canvas)
            return
        case .shout:
            rings(path, age: age, half, height, color, opacity, canvas)
        case .mirror:
            reflection(path, mark, age: age, height, color, opacity, canvas)
        case .drip:
            drops(path, mark, age: age, half, height, color, main)
        case .split where age > 0.25:
            let apart: Double = 0.5 * slowing((age - 0.25) / 0.35) + 0.07 * sin(age * 1.4 + Double(mark.place))
            pieces(path, mark, apart: max(apart, 0), half, height, color, main)
            return
        case .explode where age > 0.2:
            // Out with a bang, back together, and a crack stays.
            let time: Double = age - 0.2
            let apart: Double = 7 * slowing(time / 0.35) * (1 - smooth((time - 0.35) / 0.9)) + 0.4
            main.opacity = opacity * (1 - 0.5 * limited(apart / 7))
            pieces(path, mark, apart: apart, half, height, color, main)
            return
        case .cut where age > 0.25:
            halves(path, part: slowing((age - 0.25) / 0.15), half, height, color, main)
            return
        case .sink:
            underwater(path, mark, age: age, half, height, color, opacity, canvas)
            return
        case .glitch, .vanish:
            strips(path, act, mark, age: age, half, height, color, opacity, canvas)
            return
        case .hollow:
            main.opacity = opacity * (1 - 0.92 * smooth(age / 0.7))
            var edge = canvas
            edge.opacity = opacity
            edge.stroke(path, with: .color(color), lineWidth: CGFloat(height * 0.025))
        case .sway:
            let side: Double = sin(age * 1.6) * 0.13 * height * smooth(age / 0.5)
            main.opacity = opacity * 0.55
            main.translateBy(x: CGFloat(side), y: 0)
            var other = canvas
            other.opacity = opacity * 0.55
            other.translateBy(x: CGFloat(-side), y: CGFloat(side * 0.25))
            other.fill(path, with: .color(color))
        case .shine:
            main.fill(path, with: .color(color))
            shine(path, mark, age: age, half, height, main)
            return
        case .strike:
            let part: Double = slowing((age - 0.1) / 0.22)
            main.opacity = opacity * (1 - 0.5 * part)
            main.fill(path, with: .color(color))
            guard mark.isLast, part > 0 else { return }
            var line = canvas
            line.opacity = opacity
            let from = CGPoint(x: -mark.left - height * 0.2, y: -height * 0.42)
            let far: Double = (mark.long + height * 0.4) * part
            var bar = Path()
            bar.move(to: from)
            bar.addLine(to: CGPoint(x: Double(from.x) + far, y: -height * (0.42 + 0.16 * part)))
            line.stroke(bar, with: .color(color), lineWidth: CGFloat(height * 0.14))
            return
        case .jail:
            main.opacity = opacity * (1 - 0.45 * smooth(age / 0.6))
            main.fill(path, with: .color(color))
            if mark.isLast { bars(mark, age: age, height, color, opacity, canvas) }
            return
        case .spikes:
            spikes(mark, age: age, half, height, color, opacity, canvas)
        case .limp:
            main.fill(path, with: .color(color))
            main.opacity = opacity * 0.75 * smooth((age - 0.3 - Double(mark.place) * 0.2) / 0.6)
            main.fill(path, with: .color(.gray))
            return
        case .search:
            // Nearly dark, but for a small light that moves over the word.
            let part: Double = smooth(age / 0.7)
            main.opacity = opacity * (1 - 0.78 * part)
            main.fill(path, with: .color(color))
            let x: Double = mark.long * (0.5 + 0.55 * sin(age * 1.5 - 1.2)) - mark.left
            let light = Gradient(colors: [color, color, color.opacity(0)])
            var spot = canvas
            spot.opacity = opacity * part
            spot.fill(path, with: .radialGradient(light, center: CGPoint(x: x, y: -height / 2), startRadius: 0, endRadius: CGFloat(height * 0.85)))
            return
        case .forget:
            // The letters go one at a time, in no order, and only a blank stays.
            let late: Double = 0.4 + 1.8 * chance(mark.place, mark.of + 90)
            let part: Double = smooth((age - late) / 0.45)
            main.opacity = opacity * (1 - 0.93 * part)
            var blank = canvas
            blank.opacity = opacity * 0.7 * part
            blank.fill(Path(CGRect(x: half * 0.2, y: -height * 0.05, width: half * 1.6, height: height * 0.05)), with: .color(color))
        default:
            break
        }
        main.fill(path, with: .color(color))
    }

    /// Copies where the letter was a moment ago. Far apart they are a ghost's trail, close together they are motion blur.
    private func trail(_ path: Path, _ act: WordAct, _ mark: LetterMark, age: Double, steps: Int, lag: Double, share: Double,
                       _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        let here = Pose.of(act, place: mark.place, of: mark.of, age: age)
        for step in stride(from: steps, to: 0, by: -1) {
            let before = Pose.of(act, place: mark.place, of: mark.of, age: age - Double(step) * lag)
            let x: Double = (before.x - here.x) * height
            let y: Double = (before.y - here.y) * height
            if abs(x) + abs(y) < height * 0.008 { continue }          // it stands still, so there is no trail
            var spot = canvas
            spot.translateBy(x: CGFloat(x), y: CGFloat(y))
            spot.opacity = opacity * share * (1 - Double(step) / Double(steps + 1))
            spot.fill(path, with: .color(color))
        }
    }

    /// The word repeats itself upwards, fainter each time.
    private func copies(_ path: Path, age: Double, _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        let count = 4
        let flow: Double = age / 0.7
        let moved: Double = flow - flow.rounded(.down)
        for number in stride(from: count - 1, through: 0, by: -1) {
            let far: Double = Double(number) + moved
            if far > flow { continue }          // not sent out yet
            let fade: Double = 1 - far / Double(count)
            var spot = canvas
            spot.translateBy(x: CGFloat(far * height * 0.09), y: CGFloat(-far * height * 0.2))
            spot.opacity = opacity * 0.5 * fade * fade
            spot.fill(path, with: .color(color))
        }
    }

    private func glow(_ path: Path, age: Double, _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        let strength: Double = smooth(age / 1.2) * (0.8 + 0.2 * sin(age * 1.8))
        var spot = canvas
        spot.opacity = opacity * 0.05 * strength
        for ring in 1...10 {
            let wide: Double = height * 0.55 * pow(Double(ring) / 10, 1.6)
            spot.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: CGFloat(wide), lineCap: .round, lineJoin: .round))
        }
    }

    /// Cuts a letter into five wedges that spring apart and then hang there, close enough to read.
    private func pieces(_ path: Path, _ mark: LetterMark, apart: Double, _ half: Double, _ height: Double,
                        _ color: Color, _ canvas: GraphicsContext) {
        let seed: Int = mark.place * 7 + mark.of
        let middleX: Double = half * (0.8 + 0.4 * chance(seed, 1))
        let middleY: Double = -height * (0.35 + 0.3 * chance(seed, 2))
        let count = 5
        func angle(_ number: Int) -> Double {
            (Double(number) + 0.5 * chance(seed, 10 + number % count)) / Double(count) * 2 * Double.pi
        }
        for number in 0..<count {
            let from: Double = angle(number)
            let to: Double = number == count - 1 ? angle(0) + 2 * Double.pi : angle(number + 1)
            let way: Double = (from + to) / 2
            let far: Double = height * (0.05 + 0.09 * chance(seed, 20 + number)) * apart
            let turn: Double = (chance(seed, 30 + number) - 0.5) * 0.5 * apart
            var wedge = Path()
            wedge.move(to: CGPoint(x: middleX, y: middleY))
            for edge in [from, way, to] {
                wedge.addLine(to: CGPoint(x: middleX + cos(edge) * height * 3, y: middleY + sin(edge) * height * 3))
            }
            wedge.closeSubpath()
            var spot = canvas
            spot.translateBy(x: CGFloat(middleX + cos(way) * far), y: CGFloat(middleY + sin(way) * far))
            spot.rotate(by: .radians(turn))
            spot.translateBy(x: CGFloat(-middleX), y: CGFloat(-middleY))
            spot.clip(to: wedge)
            spot.fill(path, with: .color(color))
        }
    }

    /// A glowing edge crosses the whole word. Behind it the letters are coal: dark, with a hot rim and ember patches, so they stay readable.
    private func scorch(_ path: Path, _ mark: LetterMark, age: Double, _ half: Double, _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        inkLetter(path, Self.fireColors, height, opacity, canvas)
        let sweep: Double = limited((age - 0.2) / 2.2)
        guard sweep > 0 else { return }
        // The edge is measured along the word, so that it runs on from one letter to the next.
        let reach: Double = mark.long + height * 0.9
        let front: Double = -height * 0.45 + reach * sweep - mark.left
        let top: Double = -height * 1.2
        let bottom: Double = height * 0.3
        let far: Double = -mark.left - height
        var burned = Path()
        burned.move(to: CGPoint(x: far, y: top))
        for step in 0...8 {
            let y: Double = top + (bottom - top) * Double(step) / 8
            let rise: Double = y / height
            let jag: Double = (sin(rise * 7.3) * 0.05 + sin(rise * 17) * 0.025) * height
            burned.addLine(to: CGPoint(x: front + jag, y: y))
        }
        burned.addLine(to: CGPoint(x: far, y: bottom))
        burned.closeSubpath()
        var coal = canvas
        coal.opacity = opacity
        coal.clip(to: path)
        coal.clip(to: burned)
        coal.fill(path, with: .color(Color(red: 0.3, green: 0.15, blue: 0.12)))
        for number in 0..<3 {
            let seed: Int = mark.place * 3 + number
            let pulse: Double = 0.5 + 0.5 * sin(age * 2.6 + Double(seed) * 1.7)
            let x: Double = half * 2 * (0.2 + 0.3 * Double(number))
            let y: Double = -height * (0.25 + 0.4 * chance(seed, 92))
            let size: Double = height * (0.16 + 0.08 * chance(seed, 96))
            var patch = coal
            patch.opacity = opacity * (0.22 + 0.2 * pulse)
            patch.fill(Path(ellipseIn: CGRect(x: x - size, y: y - size, width: size * 2, height: size * 2)), with: .color(Color(red: 1, green: 0.45, blue: 0.12)))
        }
        let band: Double = height * 0.5
        let heat = Gradient(colors: [Color(red: 1, green: 0.45, blue: 0.1).opacity(0), Color(red: 1, green: 0.5, blue: 0.12).opacity(0.85), Color(red: 1, green: 0.9, blue: 0.6)])
        let from = CGPoint(x: front - band, y: 0)
        let to = CGPoint(x: front, y: 0)
        coal.fill(Path(CGRect(x: front - band, y: top, width: band + height * 0.05, height: bottom - top)), with: .linearGradient(heat, startPoint: from, endPoint: to))
        let glowing: Double = 0.62 + 0.28 * sin(age * 2.4 + mark.left * 0.02)
        coal.stroke(path, with: .color(Color(red: 1, green: 0.52, blue: 0.2).opacity(glowing)), lineWidth: CGFloat(height * 0.09))
        guard sweep < 1, front > -height * 0.1, front < half * 2 + height * 0.1 else { return }
        for number in 0..<3 {
            let seed: Int = mark.place * 5 + number
            let life: Double = age * 1.7 + chance(seed, 93) * 3
            let part: Double = life - life.rounded(.down)
            let x: Double = front + (chance(seed, 94) - 0.5) * height * 0.3
            let y: Double = -height * (0.1 + 0.8 * chance(seed, 95)) - part * height * 0.55
            var spark = canvas
            spark.opacity = opacity * (1 - part)
            let size: Double = height * 0.014
            spark.fill(Path(ellipseIn: CGRect(x: x - size, y: y - size, width: size * 2, height: size * 2)), with: .color(Color(red: 1, green: 0.75, blue: 0.35)))
        }
    }

    /// Outlines that race outwards from a shout.
    private func rings(_ path: Path, age: Double, _ half: Double, _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        for number in 0..<3 {
            let flow: Double = age / 0.9 - Double(number) / 3
            guard flow > 0 else { continue }
            let part: Double = flow - flow.rounded(.down)
            let size: Double = 1 + 0.55 * part
            var spot = canvas
            spot.translateBy(x: CGFloat(half), y: CGFloat(-height / 2))
            spot.scaleBy(x: CGFloat(size), y: CGFloat(size))
            spot.translateBy(x: CGFloat(-half), y: CGFloat(height / 2))
            spot.opacity = opacity * 0.5 * (1 - part) * (1 - part)
            spot.stroke(path, with: .color(color), lineWidth: CGFloat(height * 0.02))
        }
    }

    private func reflection(_ path: Path, _ mark: LetterMark, age: Double, _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        var spot = canvas
        let lean: Double = 0.1 * sin(age * 1.5 + Double(mark.place) * 0.4)
        spot.translateBy(x: 0, y: CGFloat(height * 0.06))
        spot.concatenate(CGAffineTransform(a: 1, b: 0, c: CGFloat(lean), d: -0.6, tx: 0, ty: 0))
        spot.opacity = opacity * 0.38 * smooth(age / 0.6)
        spot.fill(path, with: .color(color))
    }

    /// Drops that gather under the letter, stretch and let go.
    private func drops(_ path: Path, _ mark: LetterMark, age: Double, _ half: Double, _ height: Double, _ color: Color, _ canvas: GraphicsContext) {
        for number in 0..<2 {
            let seed: Int = mark.place * 5 + number
            // A drop only hangs where the letter reaches the line.
            var tries: [Double] = []
            for k in 0..<6 {
                let roll: Double = chance(seed, 50 + k)
                let along: Double = 0.12 + 0.76 * roll
                tries.append(half * 2 * along)
            }
            guard let x = tries.first(where: { path.contains(CGPoint(x: $0, y: -height * 0.05)) }) else { continue }
            let flow: Double = age / (1.5 + chance(seed, 60)) - chance(seed, 61) * 0.5
            guard flow > 0 else { continue }
            let part: Double = flow - flow.rounded(.down)
            let wide: Double = height * 0.045
            let hang: Double = height * 0.3 * smooth(part / 0.55) * (1 - smooth((part - 0.6) / 0.3))
            let thread = CGRect(x: x - wide / 2, y: -height * 0.08, width: wide, height: height * 0.08 + hang)
            canvas.fill(Path(roundedRect: thread, cornerRadius: CGFloat(wide / 2)), with: .color(color))
            let late: Double = limited((part - 0.5) / 0.5)
            let y: Double = part < 0.5 ? hang : height * (0.29 + 0.75 * late * late)
            let round: Double = wide * 0.95 * smooth(part / 0.4)
            var drop = canvas
            drop.opacity = canvas.opacity * (1 - smooth((late - 0.6) / 0.4))
            drop.fill(Path(ellipseIn: CGRect(x: x - round, y: y - round * 1.2, width: round * 2, height: round * 2.4)), with: .color(color))
        }
    }

    /// Sliced once, right through, and the halves slip.
    private func halves(_ path: Path, part: Double, _ half: Double, _ height: Double, _ color: Color, _ canvas: GraphicsContext) {
        let wide: Double = height * 3
        for side in [-1.0, 1.0] {
            var area = Path()
            area.move(to: CGPoint(x: half - wide, y: -height / 2 + wide * 0.22))
            area.addLine(to: CGPoint(x: half + wide, y: -height / 2 - wide * 0.22))
            area.addLine(to: CGPoint(x: half + wide, y: -height / 2 + side * wide))
            area.addLine(to: CGPoint(x: half - wide, y: -height / 2 + side * wide))
            area.closeSubpath()
            var spot = canvas
            spot.translateBy(x: CGFloat(-side * height * 0.07 * part), y: CGFloat(side * height * 0.035 * part))
            spot.clip(to: area)
            spot.fill(path, with: .color(color))
        }
    }

    /// The water stands halfway up the letters, and what is below it shimmers.
    private func underwater(_ path: Path, _ mark: LetterMark, age: Double, _ half: Double, _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        let level: Double = -height * 0.55 * smooth(age / 1.4)
        let wide: Double = half * 2 + height
        for isBelow in [true, false] {
            var area = Path()
            for step in 0...12 {
                let x: Double = -height / 2 + wide * Double(step) / 12
                let y: Double = level + sin(x / height * 5 + Double(mark.place) * 3 + age * 3) * height * 0.04
                let point = CGPoint(x: x, y: y)
                if step == 0 { area.move(to: point) } else { area.addLine(to: point) }
            }
            let far: Double = isBelow ? height : -height * 2
            area.addLine(to: CGPoint(x: wide, y: far))
            area.addLine(to: CGPoint(x: -height / 2, y: far))
            area.closeSubpath()
            var spot = canvas
            spot.clip(to: area)
            spot.opacity = opacity * (isBelow ? 0.42 : 1)
            if isBelow { spot.translateBy(x: CGFloat(sin(age * 2.4 + Double(mark.place)) * height * 0.04), y: 0) }
            spot.fill(path, with: .color(color))
        }
    }

    /// Thin slices of a letter. Glitching they jump sideways for a moment, vanishing they blow away and come back.
    private func strips(_ path: Path, _ act: WordAct, _ mark: LetterMark, age: Double, _ half: Double, _ height: Double,
                        _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        let count = act == .glitch ? 6 : 9
        let tall: Double = height * 1.5 / Double(count)
        for number in 0..<count {
            let seed: Int = number + mark.of * 3          // the same for the whole word, so a slice runs through it
            var x: Double = 0
            var seen: Double = 1
            if act == .glitch {
                let round: Double = age.truncatingRemainder(dividingBy: 1.5)
                let step = Int(age * 12) % 997
                if round < 0.34 { x = (chance(seed, step) - 0.5) * 0.5 * height }
            } else {
                let round: Double = (age / 3.6 - (age / 3.6).rounded(.down)) * 3.6
                let late: Double = 0.5 + Double(mark.place) * 0.07 + Double(number) * 0.05 + chance(seed + mark.place, 71) * 0.15
                let gone: Double = smooth((round - late) / 0.7) * (1 - smooth((round - 2.5) / 0.8))
                x = gone * height * (0.35 + 0.6 * chance(seed, 72))
                seen = 1 - 0.95 * gone
            }
            let top: Double = -height * 1.25 + tall * Double(number)
            var spot = canvas
            spot.translateBy(x: CGFloat(x), y: 0)
            spot.clip(to: Path(CGRect(x: -height, y: top, width: half * 2 + height * 2, height: tall + height * 0.004)))
            spot.opacity = opacity * seen
            spot.fill(path, with: .color(color))
        }
    }

    /// A streak of light slides over the word.
    func shine(_ path: Path, _ mark: LetterMark, age: Double, _ half: Double, _ height: Double, _ canvas: GraphicsContext) {
        let round: Double = age.truncatingRemainder(dividingBy: 2.4)
        let x: Double = (round * 5 - 1 - Double(mark.place) * 0.62) * height
        guard x > -height, x < half * 2 + height else { return }
        var spot = canvas
        spot.clip(to: path)
        for wide in [0.5, 0.2] {
            var streak = Path()
            streak.move(to: CGPoint(x: x - wide * height, y: height * 0.3))
            streak.addLine(to: CGPoint(x: x + wide * height, y: height * 0.3))
            streak.addLine(to: CGPoint(x: x + (wide + 0.5) * height, y: -height * 1.3))
            streak.addLine(to: CGPoint(x: x + (0.5 - wide) * height, y: -height * 1.3))
            streak.closeSubpath()
            spot.fill(streak, with: .color(.white.opacity(0.45)))
        }
    }

    /// Spikes that shoot out from behind a letter.
    private func spikes(_ mark: LetterMark, age: Double, _ half: Double, _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        let grown: Double = slowing((age - 0.1) / 0.25) * (1 + 0.06 * sin(age * 23) * exp(-age * 1.5))
        guard grown > 0 else { return }
        var all = Path()
        for number in 0..<13 {
            let angle: Double = Double(number) / 13 * 2 * Double.pi + chance(mark.place, number) * 0.3
            let dx: Double = cos(angle)
            let dy: Double = sin(angle)
            let edge: Double = 0.8 / max(abs(dx) / max(half, 1), abs(dy) / (height / 2))
            let x: Double = half + dx * edge
            let y: Double = -height / 2 + dy * edge
            let long: Double = height * (0.22 + 0.16 * chance(mark.place, number + 20)) * grown
            let wide: Double = height * 0.07
            all.move(to: CGPoint(x: x - dy * wide, y: y + dx * wide))
            all.addLine(to: CGPoint(x: x + dx * long, y: y + dy * long))
            all.addLine(to: CGPoint(x: x + dy * wide, y: y - dx * wide))
            all.closeSubpath()
        }
        var spot = canvas
        spot.opacity = opacity * 0.38
        spot.fill(all, with: .color(color))
    }

    /// Prison bars that drop in front of a whole word, one after another.
    private func bars(_ mark: LetterMark, age: Double, _ height: Double, _ color: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        let left: Double = -mark.left - height * 0.15
        let long: Double = mark.long + height * 0.3
        let count = max(Int(long / (height * 0.4)), 3)
        var upright = Path()
        for number in 0...count {
            let part: Double = limited((age - 0.15 - Double(number) * 0.05) / 0.25)
            guard part > 0 else { continue }
            let fall: Double = -height * 2 * (1 - part * part)
            let x: Double = left + long * Double(number) / Double(count)
            upright.move(to: CGPoint(x: x, y: fall - height * 1.12))
            upright.addLine(to: CGPoint(x: x, y: fall + height * 0.12))
        }
        var spot = canvas
        spot.opacity = opacity
        spot.stroke(upright, with: .color(color), lineWidth: CGFloat(height * 0.05))
        var rails = Path()
        for y in [-height * 1.12, height * 0.12] {
            rails.move(to: CGPoint(x: left - height * 0.06, y: y))
            rails.addLine(to: CGPoint(x: left + long + height * 0.06, y: y))
        }
        spot.opacity = opacity * smooth((age - 0.7) / 0.25)
        spot.stroke(rails, with: .color(color), lineWidth: CGFloat(height * 0.06))
    }
}
