import SwiftUI

// What plays while nobody sings: a big equalizer whose bars grow from the top and the bottom of the screen.
// Three ways lead from its bars to the first line, and from the last line back to the bars.

/// A way from the bars to the words or back.
enum Passage { case curtain, halves, line }

private struct NeonColors {
    let middle: Ink
    let edge: Ink

    /// The two strongest colours of the cover at full strength, because they glow.
    init(cover: [Ink], mood: Mood) {
        // As bright as light needs to be. The hue stays exactly as it is on the cover.
        func lit(_ ink: Ink) -> Ink {
            let shade = mood.shade(ink)
            return shade.times(1 / max(shade.strongest, 0.22))
        }
        let found = Array(cover.striking.prefix(4))
        guard let lead = mood.choice(of: found) ?? found.first else {
            middle = Ink(red: 0.86, green: 0.88, blue: 0.95)             // a grey cover gets white light
            edge = Ink(red: 0.6, green: 0.62, blue: 0.7)
            return
        }
        let first = lit(lead)
        let second = found.filter { $0 != lead }.map(lit).max { $0.distance(first) < $1.distance(first) } ?? first
        middle = first
        edge = second.distance(first) < 0.03 ? first.mixed(.white, 0.45) : second
    }
}

extension WallPainter {
    private static let bars = 72

    /// How loud a part of the sound is, from 0 (deep) to 1 (high).
    func loudness(_ place: Double) -> Double {
        let list = spectrum.isEmpty ? bands : spectrum
        guard list.count > 1 else { return 0 }
        let spot: Double = limited(place) * Double(list.count - 1)
        let low = min(Int(spot), list.count - 2)
        return list[low] + (list[low + 1] - list[low]) * (spot - Double(low))
    }

    /// Build-ups take the light away, and a drop sends every bar to its full height.
    private func loud(_ place: Double) -> Double {
        let level: Double = loudness(place) * (1 - 0.95 * count.tension) + 0.9 * count.blast
        return min(max(level, 0.015), 1)
    }

    /// How long the curtain takes to close.
    static let shutting: Double = 0.36

    /// Calm and sad lines rise out of a line of sound. The others take turns, and a chorus always gets the curtain.
    func passage(_ line: Int) -> Passage {
        let block = blocks[line]
        if block.mood == .sad || block.mood == .calm { return .line }
        if block.opensChorus { return .curtain }
        return blocks[..<line].filter(\.isBreak).count % 2 == 1 ? .curtain : .halves
    }

    func neon(_ canvas: GraphicsContext, _ index: Int) {
        let block = blocks[index]
        let age: Double = time - block.start
        let next = index + 1
        let until: Double = next < blocks.count ? blocks[next].start - time : 1000
        let comesFromWall = index > 0 && blocks[index - 1].airy == nil
        let goesToWall = next < blocks.count && blocks[next].airy == nil

        var power: Double = smooth(age / 0.9)
        if let end = titleEnd(index) {
            if time < end + 0.2 { showTitle(canvas, index, until: end) }
            power = next < blocks.count && blocks[next].start == end ? 0 : smooth((time - end + 0.35) / 0.9)
        }
        var shut: (Double) -> Double = { _ in 0 }

        // The last line turns into bars.
        if comesFromWall, age < 1.2 {
            let way = passage(index - 1)
            let letters = age < 0.6 ? flyers(index - 1, restView(index)) : []
            switch way {
            case .curtain:
                power = 1
                if age < Self.shutting { fill(letters, canvas) }
                shut = { away in
                    self.closing(age / Self.shutting, away) * (1 - self.opening(age - Self.shutting - 0.04, away))
                }
            case .halves:
                power = smooth((age - 0.15) / 0.6)
                halves(letters, 1 - slowing(age / 0.45), canvas)
            case .line:
                power = smooth((age - 0.3) / 0.7)
                rise(letters, 1 - smooth(age / 0.4), line: slowing(age / 0.2) * (1 - smooth((age - 0.4) / 0.35)), canvas, block.mood)
            }
        }
        // The bars turn into the next line.
        if goesToWall, until < 0.8 {
            switch passage(next) {
            case .curtain:
                let done: Double = 1 - (until - 0.02) / Self.shutting
                shut = { away in self.closing(done, away) }
            case .halves:
                power *= smooth((until - 0.05) / 0.45)
                halves(flyers(next, camera(next, 0)), snapping(1 - until / 0.5), canvas)
            case .line:
                power *= smooth((until - 0.25) / 0.4)
                rise(flyers(next, camera(next, 0)), slowing(1 - until / 0.42), line: slowing((0.75 - until) / 0.35), canvas, blocks[next].mood)
            }
        }
        if power > 0.01 || (goesToWall && until < 0.8) { equalizer(canvas, power, block.mood, shut) }
    }

    /// What is left of the change during the first moments of a line. It lies above the words.
    func passageEnd(_ canvas: GraphicsContext, _ line: Int) {
        let age: Double = time - blocks[line].start
        guard blocks[line].airy == nil, age < 1.2 else { return }
        switch passage(line) {
        case .curtain:
            if age < 0.85 { equalizer(canvas, 0, blocks[line - 1].mood) { away in 1 - self.opening(age - 0.03, away) } }
        case .halves:
            // A thin flash where the halves met.
            guard age < 0.4, let box = frame(flyers(line, camera(line, age))) else { return }
            let left: Double = exp(-age * 9)
            let wide: Double = Double(box.width) * (1.25 - 0.2 * left)
            let thick: Double = Double(size.height) * (0.003 + 0.004 * left)
            let flash = CGRect(x: Double(box.midX) - wide / 2, y: Double(box.midY) - thick / 2, width: wide, height: thick)
            canvas.fill(Path(roundedRect: flash, cornerRadius: CGFloat(thick / 2)), with: .color(.white.opacity(left)))
        case .line:
            guard let box = frame(flyers(line, camera(line, age))) else { return }
            wave(box, 1, calm: smooth(age / 0.6), canvas, blocks[line].mood, opacity: 1 - smooth((age - 0.5) / 0.7))
        }
    }

    // MARK: Curtain

    /// The middle bars meet first, the outer ones a moment later.
    private func closing(_ part: Double, _ away: Double) -> Double { smooth((part - away * 0.32) / 0.68) }
    private func opening(_ age: Double, _ away: Double) -> Double { slowing((age - away * 0.2) / 0.5) }

    // MARK: Halves

    private func outline(_ letter: Flyer) -> Path {
        var path = Path()
        for ring in letter.rings { path.addLines(ring); path.closeSubpath() }
        return path
    }

    private func fill(_ letters: [Flyer], _ canvas: GraphicsContext) {
        for letter in letters { canvas.fill(outline(letter), with: .color(letter.color)) }
    }

    private func frame(_ letters: [Flyer]) -> CGRect? {
        var box = CGRect.null
        for letter in letters { box = box.union(outline(letter).boundingRect) }
        return box.isNull ? nil : box
    }

    /// Goes a little too far and comes back, but is exactly in place at the end.
    private func snapping(_ value: Double) -> Double {
        let left: Double = limited(value) - 1
        return 1 + 2.2 * left * left * left + 1.2 * left * left
    }

    /// Cuts the line in two. The upper half belongs to the bars at the top, the lower half to those at the bottom.
    private func halves(_ letters: [Flyer], _ part: Double, _ canvas: GraphicsContext) {
        guard part > 0, let box = frame(letters) else { return }
        let away: CGFloat = CGFloat(1 - part)
        for isTop in [true, false] {
            let way: CGFloat = isTop ? -1 : 1
            let reach: CGFloat = isTop ? box.maxY : size.height - box.minY
            var half = canvas
            half.translateBy(x: way * away * size.width * 0.035, y: way * away * (reach + 20))
            half.clip(to: Path(CGRect(x: -size.width, y: isTop ? box.minY - size.height : box.midY,
                                      width: size.width * 3, height: isTop ? box.height / 2 + size.height : box.height / 2 + size.height)))
            fill(letters, half)
        }
    }

    // MARK: Line

    /// The words come up from behind a line of sound.
    private func rise(_ letters: [Flyer], _ part: Double, line: Double, _ canvas: GraphicsContext, _ mood: Mood) {
        guard let box = frame(letters) else { return }
        if part > 0 {
            var words = canvas
            words.clip(to: Path(CGRect(x: 0, y: -size.height, width: size.width, height: bottom(box) + size.height)))
            words.translateBy(x: 0, y: CGFloat(1 - part) * (box.height + 30))
            fill(letters, words)
        }
        wave(box, line, calm: 0, canvas, mood, opacity: min(line * 3, 1))
    }

    private func bottom(_ box: CGRect) -> CGFloat { box.maxY + size.height * 0.018 }

    /// The sound as one line, the bass in the middle.
    private func wave(_ box: CGRect, _ long: Double, calm: Double, _ canvas: GraphicsContext, _ mood: Mood, opacity: Double) {
        guard long > 0.01, opacity > 0.01 else { return }
        let colors = NeonColors(cover: cover, mood: mood)
        let half: Double = min(Double(box.width) * 0.62 + 40, Double(size.width) * 0.47) * long
        let level: Double = Double(bottom(box))
        var path = Path()
        for step in 0...180 {
            let side: Double = Double(step) / 90 - 1
            let swing: Double = sin(Double(step) * 1.9 + count.flow * 14) * loudness(abs(side)) * (1 - side * side)
            let point = CGPoint(x: Double(box.midX) + side * half, y: level + swing * Double(size.height) * 0.07 * (1 - calm))
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        let shade = Gradient(colors: [colors.edge.color, colors.middle.color, colors.edge.color])
        let from = CGPoint(x: Double(box.midX) - half, y: level)
        let to = CGPoint(x: Double(box.midX) + half, y: level)
        var light = canvas
        light.opacity = opacity * 0.16
        light.stroke(path, with: .linearGradient(shade, startPoint: from, endPoint: to), style: StrokeStyle(lineWidth: size.height * 0.02, lineCap: .round, lineJoin: .round))
        light.opacity = opacity
        light.stroke(path, with: .linearGradient(shade, startPoint: from, endPoint: to), style: StrokeStyle(lineWidth: size.height * 0.005, lineCap: .round, lineJoin: .round))
    }

    // MARK: Bars

    /// - Parameter shut: how far a bar has closed over the screen, by its distance from the middle
    private func equalizer(_ canvas: GraphicsContext, _ power: Double, _ mood: Mood, _ shut: (Double) -> Double) {
        let colors = NeonColors(cover: cover, mood: mood)
        let width = Double(size.width)
        let height = Double(size.height)
        let gap: Double = width / Double(Self.bars)
        // Every 32 beats the bass moves from the middle to the sides, or back.
        let turn = (count.count / 32) % 2
        let change: Double = count.count % 32 == 0 ? smooth(count.since / 0.6) : 1

        var light = canvas
        light.blendMode = .plusLighter
        // The edges themselves glow with the bass.
        let bass: Double = loud(0.04) * power
        let glow: Double = height * 0.34
        for isTop in [true, false] {
            let strip = CGRect(x: 0, y: isTop ? 0 : height - glow, width: width, height: glow)
            let shine = Gradient(colors: [colors.middle.color.opacity(0.24 * bass), colors.middle.color.opacity(0)])
            light.fill(Path(strip), with: .linearGradient(shine, startPoint: CGPoint(x: 0, y: isTop ? 0 : height),
                                                          endPoint: CGPoint(x: 0, y: isTop ? glow : height - glow)))
        }

        for number in 0..<Self.bars {
            let side: Double = (Double(number) + 0.5) / Double(Self.bars) * 2 - 1
            let away = abs(side)
            let here: Double = loud(turn == 0 ? away : 1 - away)
            let last: Double = change < 1 ? loud(turn == 0 ? 1 - away : away) : here
            let level: Double = last + (here - last) * change
            let closed: Double = shut(away)
            let play: Double = height * 0.31 * level * power
            let tall: Double = play + (height / 2 + 1 - play) * closed
            let thick: Double = gap * (0.6 + 0.43 * smooth((closed - 0.5) / 0.5))          // no gaps in a closed curtain
            guard tall > 1 else { continue }
            let x: Double = (Double(number) + 0.5) * gap
            let ink = colors.middle.mixed(colors.edge, away)
            let hot = ink.mixed(.white, (0.35 + 0.35 * level) * (1 - 0.8 * closed)).color
            let shade = Gradient(colors: [ink.times(0.72).color, ink.color, hot])
            for isTop in [true, false] {
                let edge: Double = isTop ? 0 : height
                let tip: Double = isTop ? tall : height - tall
                // It starts outside the screen, so that only the tip is round.
                let bar = CGRect(x: x - thick / 2, y: isTop ? -thick : tip, width: thick, height: tall + thick)
                let halo = bar.insetBy(dx: -thick * 0.55, dy: -thick * 0.55)
                light.fill(Path(roundedRect: halo, cornerRadius: CGFloat(thick)), with: .color(ink.color.opacity(0.13)))
                canvas.fill(Path(roundedRect: bar, cornerRadius: CGFloat(thick / 2 * (1 - closed))),
                            with: .linearGradient(shade, startPoint: CGPoint(x: x, y: edge), endPoint: CGPoint(x: x, y: tip)))
            }
        }
    }
}
