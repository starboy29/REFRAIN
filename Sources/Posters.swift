import SwiftUI

// Posters that move: flat colour, hard edges and big type. Bars, split screens, waves of letters, giant words and nested frames.
// They take turns with the airy scenes in the verses, and share their words and timing.

extension AiryStage {
    private func box(_ x: Double, _ y: Double, _ wide: Double, _ high: Double) -> Path {
        Path(CGRect(x: x - wide / 2, y: y - high / 2, width: wide, height: high))
    }

    private func time(_ word: Int) -> Double { times.isEmpty ? 0 : times[min(max(word, 0), times.count - 1)] }

    private func width(_ word: Int, _ cap: Double) -> Double { line.words[word].width * cap / line.height }

    /// The words in a number of rows of about the same length.
    private func rows(_ count: Int) -> [Range<Int>] {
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

    /// A star with many points, turning slowly.
    private func star(_ x: Double, _ y: Double, _ radius: Double, points: Int, deep: Double) -> Path {
        var path = Path()
        for step in 0..<(points * 2) {
            let angle: Double = Double(step) / Double(points) * Double.pi + clock * 0.18
            let far: Double = step % 2 == 0 ? radius : radius * deep
            let point = CGPoint(x: x + cos(angle) * far, y: y + sin(angle) * far)
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }

    /// Small marks around the edge, like on a printer's sheet.
    private func marks(_ canvas: GraphicsContext, _ color: Color) {
        let come: Double = slowing(age / 0.6)
        for side in [-1.0, 1.0] {
            let x: Double = 640 + side * (590 - 30 * come)
            for step in -1...1 {
                let y: Double = tall / 2 + Double(step) * 12
                canvas.fill(oval(x, y, 1.8, 1.8), with: .color(color.opacity(0.7 * come)))
            }
            let edge: Double = tall / 2 + side * tall * 0.3
            canvas.fill(box(640, edge, 150 * come, 1.2), with: .color(color.opacity(0.5)))
        }
    }

    // MARK: Bars

    /// Every part of the line on its own bar. The bars shoot in from both sides, the words rise inside them.
    func bars(_ canvas: GraphicsContext) {
        let count = min(max((line.words.count + 1) / 2, 1), 4)
        let parts = rows(count)
        canvas.fill(star(640, tall / 2, tall * 0.42, points: 9, deep: 0.62), with: .color(colors.shade))
        let gap: Double = 20
        let high: Double = min((tall * 0.6 - gap * Double(parts.count - 1)) / Double(parts.count), 150)
        let whole: Double = Double(parts.count) * high + Double(parts.count - 1) * gap
        let bright = seed % parts.count
        for (number, words) in parts.enumerated() {
            let own: Double = age - time(words.lowerBound) + 0.14
            guard own > 0 else { continue }
            let way: Double = number % 2 == 0 ? 1 : -1
            let y: Double = tall * 0.52 - whole / 2 + high / 2 + Double(number) * (high + gap)
            let cap = fitting(words, box: 820, rows: 1, most: high * 0.56)
            let place = wrap(words, cap: cap, box: 3000, x: 640, y: y, .middle)
            var long: Double = Double(words.count - 1) * cap * 0.42
            for word in words { long += width(word, cap) }
            let beat: Double = 1 + 0.03 * painter.force * painter.count.punch
            let wide: Double = (long + 130) * beat
            let come: Double = slowing(own / 0.34)
            let middle: Double = 640 + way * (36 - 7 * min(age, 8))
            // It grows from the side it comes from.
            let edge: Double = middle - way * wide / 2
            let bar = box(edge + way * wide * come / 2, y, wide * come, high)
            canvas.fill(bar, with: .color(number == bright ? colors.accent : colors.pale))
            var inside = canvas
            inside.clip(to: bar)
            inside.translateBy(x: CGFloat(middle - 640), y: 0)
            for item in place { write(item, cap: cap, colors.dark, inside, from: 1.5) }
        }
        marks(canvas, colors.pale)
    }

    // MARK: Bricks

    /// The line again and again, with blocks in between, in rows that slide against each other. One band in the middle says it clearly.
    func bricks(_ canvas: GraphicsContext) {
        let high: Double = tall / 7
        let cell: Double = 430
        let small = fitting(0..<line.words.count, box: cell - 70, rows: 1, most: high * 0.42)
        for row in -3...3 where row != 0 {
            let come: Double = slowing((age - Double(abs(row)) * 0.05) / 0.4)
            let way: Double = row % 2 == 0 ? 1 : -1
            let slide: Double = way * (age * 46 - (1 - come) * 700)
            let y: Double = tall / 2 + Double(row) * high
            let start: Double = slide.truncatingRemainder(dividingBy: cell * 2)
            for column in -3...5 {
                let x: Double = Double(column) * cell + start
                guard x > -cell, x < 1280 + cell else { continue }
                if (column + row + 8) % 2 == 0 {
                    canvas.fill(box(x, y, cell - 12, high - 12), with: .color(colors.accent))
                } else {
                    for item in wrap(0..<line.words.count, cap: small, box: 3000, x: x, y: y, .middle) {
                        still(item, cap: small, colors.accent, canvas)
                    }
                }
            }
        }
        let open: Double = slowing(age / 0.3)
        canvas.fill(box(640, tall / 2, 1300, high * 1.5 * open), with: .color(colors.pale))
        let cap = fitting(0..<line.words.count, box: 1080, rows: 1, most: high * 0.8)
        write(wrap(0..<line.words.count, cap: cap, box: 3000, x: 640, y: tall / 2, .middle), cap: cap, colors.dark, canvas)
    }

    /// A word that is simply there.
    private func still(_ place: Place, cap: Double, _ color: Color, _ canvas: GraphicsContext) {
        let scale: Double = cap / line.height
        for letter in line.words[place.word].letters {
            var spot = canvas
            spot.translateBy(x: CGFloat(place.x + letter.x * scale), y: CGFloat(place.y))
            spot.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
            spot.fill(letter.path, with: .color(color))
        }
    }

    // MARK: Split

    /// Two halves of the screen in opposite colours. The words run across both and change colour at the seam.
    func split(_ canvas: GraphicsContext) {
        let come: Double = slowing(age / 0.55)
        let way: Double = seed % 2 == 0 ? 1 : -1
        let seam: Double = 640 + way * (1 - come) * 860 + sin(clock * 0.5) * 40 - way * 60 * min(age, 6) / 6
        let lean: Double = 90 * way
        func half(_ isLeft: Bool) -> Path {
            let far: Double = isLeft ? -200 : 1480
            var path = Path()
            path.move(to: CGPoint(x: far, y: -10))
            path.addLine(to: CGPoint(x: seam + lean, y: -10))
            path.addLine(to: CGPoint(x: seam - lean, y: tall + 10))
            path.addLine(to: CGPoint(x: far, y: tall + 10))
            path.closeSubpath()
            return path
        }
        let count = line.words.count > 3 ? 2 : 1
        let cap = fitting(0..<line.words.count, box: 1080, rows: count, most: 200)
        let places = wrap(0..<line.words.count, cap: cap, box: count == 1 ? 3000 : 1080, x: 640, y: tall * 0.52, .middle)
        for isLeft in [true, false] {
            var side = canvas
            side.clip(to: half(isLeft))
            side.fill(box(640, tall / 2, 1300, tall + 20), with: .color(isLeft ? colors.dark : colors.pale))
            side.fill(star(640, tall * 0.5, tall * 0.46, points: 14, deep: 0.7), with: .color(isLeft ? colors.shade : colors.tint))
            write(places, cap: cap, isLeft ? colors.pale : colors.dark, side)
        }
    }

    // MARK: Wave

    /// The letters ride on a wave, every word in its own colour.
    func snake(_ canvas: GraphicsContext) {
        let cap = min(fitting(0..<line.words.count, box: 1120, rows: 1, most: 130), 130)
        let scale: Double = cap / line.height
        let inks = [colors.pale, colors.accent, colors.second]
        let high: Double = 30 + cap * 0.32
        let long: Double = 150 + cap
        for place in wrap(0..<line.words.count, cap: cap, box: 3000, x: 640, y: tall * 0.5, .middle) {
            let own: Double = age - time(place.word)
            for (number, letter) in line.words[place.word].letters.enumerated() {
                let since: Double = own - Double(number) * 0.03
                guard since > 0 else { break }
                let come: Double = max(springy(since / 0.42), 0.02)
                let half: Double = letter.width * scale / 2
                let x: Double = place.x + letter.x * scale + half
                let phase: Double = x / long - age * 1.9
                var spot = canvas
                spot.translateBy(x: CGFloat(x), y: CGFloat(place.y - cap / 2 + sin(phase) * high))
                spot.rotate(by: .radians(atan(cos(phase) * high / long) * 0.9))
                spot.scaleBy(x: CGFloat(scale * come), y: CGFloat(scale * come))
                spot.translateBy(x: CGFloat(-letter.width / 2), y: CGFloat(line.height / 2))
                painter.perform(letter.path, letter.mark, age: since - 0.4, half: letter.width / 2, height: line.height, inks[place.word % 3], 1, spot)
            }
        }
    }

    // MARK: Giant

    /// The camera flies along inside letters that are taller than the screen, then pulls back until the line can be read as a whole.
    func giant(_ canvas: GraphicsContext) {
        let last = line.words.count - 1
        let places = wrap(0..<line.words.count, cap: 100, box: 100_000, x: 0, y: 0, .middle)
        let widths: [Double] = line.words.indices.map { width($0, 100) }
        let whole: Double = (places.last?.x ?? 0) + (widths.last ?? 0) - (places.first?.x ?? 0)
        let near: Double = tall * 0.98 / 100
        let far: Double = min(1100 / max(whole, 1), tall * 0.34 / 100)
        let now: Int = min(max(times.lastIndex { $0 <= age } ?? 0, 0), last)
        // Along the word that is being sung, from its first letters to its last.
        func focus(_ word: Int, _ since: Double) -> Double {
            let length: Double = word < last ? max(time(word + 1) - time(word), 0.2) : 0.5
            return places[word].x + widths[word] * (0.22 + 0.56 * limited(since / length))
        }
        var x: Double = focus(now, age - time(now))
        if now > 0 {
            let part: Double = smooth((age - time(now)) / 0.16)
            x = focus(now - 1, time(now) - time(now - 1)) * (1 - part) + x * part
        }
        let back: Double = smooth((age - time(last) - 0.5) / 0.55)
        let size: Double = exp(log(near) * (1 - back) + log(far) * back)
        var view = canvas
        view.translateBy(x: 640, y: CGFloat(tall / 2))
        view.scaleBy(x: CGFloat(size), y: CGFloat(size))
        view.translateBy(x: CGFloat(-x * (1 - back)), y: 0)
        // A grid and guides, as if the letters were just being drawn.
        for step in -3...3 {
            view.fill(box(x * (1 - back), Double(step) * 25, 3000, 0.25), with: .color(colors.shade))
        }
        for word in 0...now {
            still(places[word], cap: 100, word == last ? colors.accent : colors.pale, view)
        }
    }

    // MARK: Badge

    /// A small line between fine rings and marks, with the word that is sung huge and faint behind it.
    func badge(_ canvas: GraphicsContext) {
        let now: Int = min(max(times.lastIndex { $0 <= age } ?? 0, 0), line.words.count - 1)
        let since: Double = age - time(now)
        let ghost: Double = min(fitting(now..<(now + 1), box: 1500, rows: 1, most: tall * 0.44), tall * 0.44)
        var back = canvas
        back.translateBy(x: CGFloat(-since * 26), y: 0)
        for place in wrap(now..<(now + 1), cap: ghost, box: 9000, x: 660, y: tall * 0.5, .middle) { still(place, cap: ghost, colors.shade, back) }

        let come: Double = slowing(age / 0.7)
        for ring in 0..<2 {
            let radius: Double = (tall * 0.3 + Double(ring) * 26) * (0.7 + 0.3 * come)
            let from: Double = clock * (ring == 0 ? 30 : -22)
            var arc = Path()
            arc.addArc(center: CGPoint(x: 640, y: tall * 0.5), radius: CGFloat(radius), startAngle: .degrees(from),
                       endAngle: .degrees(from + (ring == 0 ? 300 : 130) * come), clockwise: false)
            canvas.stroke(arc, with: .color(ring == 0 ? colors.soft.opacity(0.55) : colors.accent), lineWidth: ring == 0 ? 1.4 : 3)
        }
        marks(canvas, colors.pale)
        let cap = fitting(0..<line.words.count, box: 760, rows: line.words.count > 6 ? 3 : 2, most: 62)
        let places = wrap(0..<line.words.count, cap: cap, box: 760, x: 640, y: tall * 0.5, .middle)
        write(places, cap: cap, colors.pale, canvas, accent: colors.accent)
        // A block wipes over each new word.
        if let place = places.first(where: { $0.word == now }), since < 0.36 {
            let wide: Double = width(now, cap) + 20
            let part: Double = slowing(since / 0.36)
            let x: Double = place.x - 10 + wide * part
            canvas.fill(Path(CGRect(x: x, y: place.y - cap - 10, width: wide * (1 - part), height: cap + 20)), with: .color(colors.accent))
        }
    }

    // MARK: Frames

    /// Frames inside frames that keep coming closer, with the cover in them.
    func frames(_ canvas: GraphicsContext) {
        let flow: Double = clock * 0.32
        let part: Double = flow - flow.rounded(.down)
        let come: Double = slowing(age / 0.6)
        let step = Int(flow) % 1000
        let plain = [colors.accent, colors.dark, colors.second, colors.shade]
        for number in stride(from: 6, through: 0, by: -1) {
            let size: Double = pow(1.42, Double(number) + part) * 0.21 * (0.6 + 0.4 * come)
            let wide: Double = 1280 * size
            let high: Double = tall * size
            guard wide < 5200 else { continue }
            let turn: Double = sin(clock * 0.4 + Double(number) * 0.5) * 0.05
            let kind = ((number - step) % 4 + 4) % 4
            var frame = canvas
            frame.translateBy(x: 640, y: CGFloat(tall / 2))
            frame.rotate(by: .radians(turn))
            let area = CGRect(x: -wide / 2, y: -high / 2, width: wide, height: high)
            frame.fill(Path(area), with: .color(plain[kind]))
            if kind % 2 == 0, let film = painter.film {
                frame.clip(to: Path(area))
                let long: Double = max(wide, high * film.aspect)
                frame.draw(film.image, in: CGRect(x: -long / 2, y: -long / film.aspect / 2, width: long, height: long / film.aspect))
            }
        }
        // A quiet middle for the words.
        let count = line.words.count > 4 ? 2 : 1
        let cap = fitting(0..<line.words.count, box: 760, rows: count, most: 92)
        let places = wrap(0..<line.words.count, cap: cap, box: count == 1 ? 3000 : 760, x: 640, y: tall * 0.5, .middle)
        let left: Double = places.map(\.x).min() ?? 340
        let right: Double = places.map { $0.x + width($0.word, cap) }.max() ?? 940
        let top: Double = (places.map(\.y).min() ?? tall / 2) - cap
        let bottom: Double = places.map(\.y).max() ?? tall / 2
        let wide: Double = (right - left + 90) * come
        let high: Double = (bottom - top + 70) * come
        canvas.fill(box((left + right) / 2, (top + bottom) / 2, wide, high), with: .color(colors.dark))
        write(places, cap: cap, colors.pale, canvas, accent: colors.accent)
    }
}

extension WallPainter {
    /// Bands of colour close over the old line and open onto the new one.
    func shutter(_ canvas: GraphicsContext, _ age: Double, _ index: Int) {
        let colors = AiryColors(cover: cover, mood: blocks[index].mood, step: count.swaps % 3)
        let inks = [colors.accent, colors.pale, colors.second]
        let count = 6
        let high: Double = Double(size.height) / Double(count)
        let width = Double(size.width)
        for number in 0..<count {
            let wait: Double = Double(number) * 0.012
            let closed: Double = slowing((age - wait) / 0.13)
            let opened: Double = smooth((age - Self.shutterTurn - wait) / 0.22)
            let from: Double = width * opened
            let to: Double = width * closed
            guard to > from else { continue }
            let isBack = number % 2 == 1
            let x: Double = isBack ? width - to : from
            canvas.fill(Path(CGRect(x: x, y: Double(number) * high - 0.5, width: to - from, height: high + 1)), with: .color(inks[(number + index) % 3]))
        }
    }

    /// When the bands cover everything, and the line behind them changes.
    static let shutterTurn: Double = 0.2
}
