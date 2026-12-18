import SwiftUI

// Three looks that borrow from film, print and video: subtitles over the cover, strips of torn paper and an old television.
// Each keeps to one idea and moves very little. They paint their own ground, so they also draw the background vocals.

extension AiryScene {
    /// These scenes cover the whole screen themselves.
    var paintsGround: Bool { self == .film || self == .paper || self == .tv }
}

extension AiryStage {
    private func time(_ word: Int) -> Double { times.isEmpty ? 0 : times[min(max(word, 0), times.count - 1)] }

    private func width(_ word: Int, _ cap: Double) -> Double { line.words[word].width * cap / line.height }

    /// The background vocals, once the ground is down.
    private func hum(_ canvas: GraphicsContext, _ color: Color) {
        let area = CGSize(width: 1280, height: tall)
        let swell: Double = 0.1 * painter.force * painter.count.punch
        EchoPainter(size: area, time: painter.time, moving: painter.moving, swell: swell, color: color, isAlone: false).paint(painter.echoes, canvas)
    }

    /// The words in a number of rows of about the same length.
    private func cutRows(_ count: Int) -> [Range<Int>] {
        let total: Double = line.words.reduce(0) { $0 + $1.width }
        var result: [Range<Int>] = []
        var first = 0
        var used: Double = 0
        for (index, word) in line.words.enumerated() {
            used += word.width
            let left = line.words.count - index - 1
            let needed = count - result.count - 1
            let isFull = used >= total * Double(result.count + 1) / Double(count) - word.width * 0.3
            if needed > 0, left >= needed, isFull || left == needed {
                result.append(first..<(index + 1))
                first = index + 1
            }
        }
        if first < line.words.count { result.append(first..<line.words.count) }
        return result
    }

    private func wobble(_ seed: Int, _ step: Int, _ amount: Double) -> Double {
        (chance(seed * 31 + step, 7) - 0.5) * 2 * amount
    }

    // MARK: Film

    /// Subtitles over the cover. The picture drifts slowly under two black bars, and the words come up quietly at the bottom.
    func film(_ canvas: GraphicsContext) {
        let come: Double = 0.6 + 0.4 * smooth(age / 0.5)
        let reach = CGRect(x: -80, y: -80, width: 1440, height: tall + 160)
        if let picture = painter.film {
            let aspect: Double = max(picture.aspect, 0.3)
            let wide: Double = max(1440, (tall + 160) * aspect) * (1.06 + 0.03 * sin(clock * 0.05))
            let high: Double = wide / aspect
            let x: Double = 640 + sin(clock * 0.043) * 16
            let y: Double = tall / 2 + cos(clock * 0.037) * 9
            var shot = canvas
            shot.opacity = come
            shot.draw(picture.image, in: CGRect(x: x - wide / 2, y: y - high / 2, width: wide, height: high))
            canvas.fill(Path(reach), with: .color(colors.dark.opacity(0.5)))
        } else {
            let top = CGPoint(x: 640, y: 0)
            let bottom = CGPoint(x: 640, y: tall)
            canvas.fill(Path(reach), with: .linearGradient(Gradient(colors: [colors.shade, colors.dark]), startPoint: top, endPoint: bottom))
        }
        let low = CGPoint(x: 640, y: tall * 0.45)
        let end = CGPoint(x: 640, y: tall)
        let fade = Gradient(colors: [Color.clear, colors.dark.opacity(0.88)])
        canvas.fill(Path(CGRect(x: -80, y: tall * 0.45, width: 1440, height: tall * 0.55 + 80)), with: .linearGradient(fade, startPoint: low, endPoint: end))
        hum(canvas, Color.white.opacity(0.2))
        let bar: Double = tall * 0.095
        canvas.fill(Path(CGRect(x: -80, y: -80, width: 1440, height: bar + 80)), with: .color(.black))
        canvas.fill(Path(CGRect(x: -80, y: tall - bar, width: 1440, height: bar + 80)), with: .color(.black))

        let count: Int = line.words.count
        let cap = fitting(0..<count, box: 780, rows: 2, most: 32)
        let places = wrap(0..<count, cap: cap, box: 780, x: 640, y: tall - bar - cap * 2.5, .middle)
        var shadow = canvas
        shadow.translateBy(x: 0, y: 2.5)
        for place in places {
            write(place, cap: cap, Color.black.opacity(0.5), shadow, from: 0.1)
            write(place, cap: cap, Color.white.opacity(0.96), canvas, from: 0.1)
        }
    }

    // MARK: Paper

    /// The edge of a piece of paper that was torn, not cut.
    private func ragged(_ x: Double, _ y: Double, _ wide: Double, _ high: Double, seed: Int, rough: Double) -> Path {
        var path = Path()
        let left: Double = x - wide / 2
        let top: Double = y - high / 2
        let steps: Int = max(Int(wide / 15), 4)
        let sides: Int = 3
        path.move(to: CGPoint(x: left, y: top + wobble(seed, 0, rough)))
        for step in 1...steps {
            let along: Double = Double(step) / Double(steps)
            path.addLine(to: CGPoint(x: left + wide * along, y: top + wobble(seed, step, rough)))
        }
        for step in 1...sides {
            let along: Double = Double(step) / Double(sides)
            path.addLine(to: CGPoint(x: left + wide + wobble(seed + 1, step, rough * 0.5), y: top + high * along))
        }
        for step in (0..<steps).reversed() {
            let along: Double = Double(step) / Double(steps)
            path.addLine(to: CGPoint(x: left + wide * along, y: top + high + wobble(seed + 2, step, rough)))
        }
        for step in (1..<sides).reversed() {
            let along: Double = Double(step) / Double(sides)
            path.addLine(to: CGPoint(x: left + wobble(seed + 3, step, rough * 0.5), y: top + high * along))
        }
        path.closeSubpath()
        return path
    }

    /// Every part of the line on its own strip of torn paper, which is stuck down one frame at a time, like stop motion.
    func paper(_ canvas: GraphicsContext) {
        hum(canvas, colors.shade)
        if let picture = painter.film {
            let come: Double = slowing(age / 0.5)
            let wide: Double = 520
            let high: Double = min(wide / max(picture.aspect, 0.5), tall * 0.8)
            let side: Double = seed % 2 == 0 ? 1 : -1
            var scrap = canvas
            scrap.translateBy(x: 640 + side * 250, y: tall * 0.5 - 24)
            scrap.rotate(by: .degrees(side * 6 + 1.2 * sin(clock * 0.08)))
            scrap.opacity = 0.92 * come
            let border = ragged(0, 0, wide + 30, high + 30, seed: seed + 90, rough: 4)
            scrap.fill(border.offsetBy(dx: 4, dy: 8), with: .color(.black.opacity(0.35)))
            scrap.fill(border, with: .color(colors.pale))
            var inside = scrap
            inside.clip(to: ragged(0, 0, wide, high, seed: seed + 91, rough: 3))
            inside.draw(picture.image, in: CGRect(x: -wide / 2, y: -high / 2, width: wide, height: high))
        }
        let parts = cutRows(min(max((line.words.count + 2) / 3, 1), 3))
        var cap: Double = 80
        for words in parts { cap = min(cap, fitting(words, box: 860, rows: 1, most: 66)) }
        let high: Double = cap * 2.1
        let pitch: Double = high * 0.92
        let whole: Double = high + Double(parts.count - 1) * pitch
        let bright: Int = seed % parts.count
        let tick: Int = Int((age * 7).rounded(.down))
        for (number, words) in parts.enumerated() {
            let own: Double = age - time(words.lowerBound) + 0.1
            guard own > 0 else { continue }
            let places = wrap(words, cap: cap, box: 4000, x: 0, y: 0, .left)
            guard let first = places.first, let last = places.last else { continue }
            let text: Double = last.x + width(last.word, cap) - first.x
            let local: [Place] = places.map { Place(word: $0.word, x: $0.x - first.x - text / 2, y: $0.y) }
            let stuck: Double = (min(own / 0.2, 1) * 4).rounded(.down) / 4
            let jitter: Int = tick * 5 + number
            let slant: Double = (chance(seed + number, 5) - 0.5) * 5 + (chance(jitter, 13) - 0.5) * 0.8
            let shift: Double = number % 2 == 0 ? -34 : 34
            let x: Double = 640 + shift + (chance(jitter, 11) - 0.5) * 2.4
            let y: Double = tall * 0.5 - whole / 2 + high / 2 + Double(number) * pitch + (chance(jitter, 12) - 0.5) * 2.4 - (1 - stuck) * 14
            var strip = canvas
            strip.translateBy(x: CGFloat(x), y: CGFloat(y))
            strip.rotate(by: .degrees(slant))
            let grow: Double = 1 + 0.12 * (1 - stuck)
            strip.scaleBy(x: CGFloat(grow), y: CGFloat(grow))
            let paperWide: Double = text + cap * 1.5
            let shape = ragged(0, 0, paperWide, high, seed: seed * 7 + number, rough: cap * 0.07)
            let isBright: Bool = number == bright
            strip.fill(shape.offsetBy(dx: 3, dy: 6), with: .color(.black.opacity(0.4)))
            strip.fill(shape, with: .color(isBright ? colors.accent : colors.pale))
            if number == 0 {
                var tape = strip
                tape.translateBy(x: CGFloat(-paperWide / 2 + 16), y: CGFloat(-high / 2 + 4))
                tape.rotate(by: .degrees(-32))
                tape.fill(Path(CGRect(x: -30, y: -10, width: 60, height: 20)), with: .color(colors.tint.opacity(0.6)))
            }
            let ink: Color = isBright ? .white : colors.dark
            for place in local { write(place, cap: cap, ink, strip, from: 0.15) }
        }
    }

    // MARK: Television

    /// An old television: a curved screen with faint scan lines, a small display in the corners and colours that split a little on the beat.
    func tv(_ canvas: GraphicsContext) {
        let screen = rounded(640, tall / 2, 1190, tall - 60, 54)
        canvas.fill(rounded(640, tall / 2, 1216, tall - 34, 68), with: .color(.black))
        var glass = canvas
        glass.clip(to: screen)
        glass.fill(screen, with: .color(colors.shade))
        let middle = CGPoint(x: 640, y: tall / 2)
        glass.fill(screen, with: .radialGradient(Gradient(colors: [colors.accent.opacity(0.22), Color.clear]), center: middle, startRadius: 0, endRadius: 700))
        hum(glass, colors.main)

        let count: Int = line.words.count
        let cap = fitting(0..<count, box: 900, rows: 3, most: 74)
        let places = wrap(0..<count, cap: cap, box: 900, x: 640, y: tall * 0.5, .middle)
        // For a moment after a new line comes in, the picture is still finding its signal.
        let lock: Double = age < 0.3 ? 1 - age / 0.3 : 0
        let frame: Int = Int((age * 30).rounded(.down))
        let tear: Double = lock * (chance(frame + seed, 3) - 0.5) * 46
        let split: Double = 1.8 + 3 * painter.force * painter.count.punch + 9 * lock
        var red = glass
        red.blendMode = .plusLighter
        red.opacity = 0.8
        red.translateBy(x: CGFloat(tear - split), y: 0)
        write(places, cap: cap, Color(red: 1, green: 0.1, blue: 0.18), red)
        var cyan = glass
        cyan.blendMode = .plusLighter
        cyan.opacity = 0.8
        cyan.translateBy(x: CGFloat(tear + split), y: 0)
        write(places, cap: cap, Color(red: 0.05, green: 0.8, blue: 1), cyan)
        var clear = glass
        clear.translateBy(x: CGFloat(tear), y: 0)
        write(places, cap: cap, Color(white: 0.97), clear)

        var rows = Path()
        var y: Double = 30
        while y < tall - 30 {
            rows.addRect(CGRect(x: 25, y: y, width: 1230, height: 1.6))
            y += 4
        }
        glass.fill(rows, with: .color(.black.opacity(0.22)))
        let phase: Double = clock * 0.08
        let roll: Double = (phase - phase.rounded(.down)) * (tall + 200) - 100
        let band = Gradient(colors: [Color.clear, Color.white.opacity(0.06), Color.clear])
        glass.fill(Path(CGRect(x: 0, y: roll, width: 1280, height: 130)), with: .linearGradient(band, startPoint: CGPoint(x: 0, y: roll), endPoint: CGPoint(x: 0, y: roll + 130)))
        glass.fill(screen, with: .radialGradient(Gradient(colors: [Color.clear, Color.black.opacity(0.5)]), center: middle, startRadius: 380, endRadius: 820))

        // The display: what the tape is doing, where it is, and how far the line has got.
        let ink = Color.white.opacity(0.85)
        var triangle = Path()
        triangle.move(to: CGPoint(x: 78, y: 52))
        triangle.addLine(to: CGPoint(x: 78, y: 72))
        triangle.addLine(to: CGPoint(x: 94, y: 62))
        triangle.closeSubpath()
        glass.fill(triangle, with: .color(ink))
        let face = Font.system(size: 20, weight: .medium, design: .monospaced)
        glass.draw(Text("PLAY").font(face).foregroundColor(ink), at: CGPoint(x: 108, y: 62), anchor: .leading)
        let total: Int = Int(max(painter.time, 0))
        let counter: String = String(format: "%d:%02d:%02d", total / 3600, (total / 60) % 60, total % 60)
        glass.draw(Text(counter).font(face).foregroundColor(ink), at: CGPoint(x: 1202, y: 62), anchor: .trailing)
        let progress: Double = min(max(age / max((times.last ?? 0) + 1.6, 1), 0), 1)
        let base: Double = tall - 66
        glass.fill(Path(CGRect(x: 520, y: base, width: 240, height: 3)), with: .color(Color.white.opacity(0.16)))
        glass.fill(Path(CGRect(x: 520, y: base, width: 240 * progress, height: 3)), with: .color(colors.accent))
    }
}
