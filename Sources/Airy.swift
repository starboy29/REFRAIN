import SwiftUI

// The airy look: one pale colour, a lot of empty space and one small scene per line, with quick pans in between.
// Verses use it, so that the big words of the chorus hit harder.

/// Ways to show lyrics. A song changes between them from part to part.
enum SongStyle { case wall, airy, poster }

enum AiryScene: CaseIterable {
    case signal, card, tiles, ball, horizon, quote
    case bars, bricks, split, snake, giant, badge, frames
    /// Subtitles over the cover, strips of torn paper, an old television. See Looks.swift.
    case film, paper, tv

    /// Flat colour and hard edges on a dark ground.
    var isPoster: Bool {
        switch self {
        case .signal, .card, .tiles, .ball, .horizon, .quote, .film: return false
        default: return true
        }
    }

    /// White words on the main colour, instead of the other way round.
    var isSolid: Bool { self == .signal || self == .ball }
}

struct AiryWord {
    var letters: [WallLetter]
    var width: Double
}

struct AiryLine {
    var scene: AiryScene
    var words: [AiryWord]
    /// How tall a capital letter is in the outlines.
    var height: Double
}

struct AiryColors {
    let pale: Color
    /// The ground of the pale scenes: a soft wash of two colours from the cover, never white.
    let ground: Color
    let ground2: Color
    let tint: Color
    let soft: Color
    let main: Color
    /// For the posters: a nearly black ground, a little lighter shapes on it, and two strong colours.
    let dark: Color
    let shade: Color
    let accent: Color
    let second: Color

    /// - Parameter step: 0, 1 or 2. On the beat, posters trade their strong colours and their dark ground.
    init(cover: [Ink], mood: Mood = .plain, step: Int = 0) {
        // A grey cover gets a grey look.
        let named = Array(cover.striking.prefix(3))
        let found = (mood.choice(of: named) ?? named.first).map(mood.shade) ?? Ink(red: 0.38, green: 0.39, blue: 0.42)
        // Dark enough to read on the pale ground, and for white words on top of it.
        let ink = found.lifted(to: 0.13).deepened(to: 0.2)
        main = ink.color
        soft = ink.mixed(.white, 0.45).color
        tint = ink.mixed(.white, 0.76).color
        pale = ink.mixed(.white, 0.93).color
        let other = cover.striking.dropFirst().first { $0.distance(found) > 0.06 } ?? found.mixed(.white, 0.5)
        ground = ink.mixed(.white, 0.58).color
        ground2 = mood.shade(other).lifted(to: 0.13).deepened(to: 0.2).mixed(.white, 0.66).color
        let one = mood.shade(found).lifted(to: 0.26)
        let two = mood.shade(other).lifted(to: 0.3)
        accent = step == 1 ? two.color : one.color
        second = step == 1 ? one.color : two.color
        let grounds: [Ink] = [found, other, named.dropFirst(2).first ?? found.mixed(other, 0.5)]
        let hue = grounds[step % 3]
        let night = hue.deepened(to: 0.02)
        dark = night.color
        shade = night.mixed(hue.lifted(to: 0.2), 0.18).color
    }
}

extension WallPainter {
    /// One whole line in its scene. Everything is measured in points of a screen that is 1280 wide.
    func airy(_ whole: GraphicsContext, _ index: Int) {
        guard let line = blocks[index].airy else { return }
        let colors = AiryColors(cover: cover, mood: blocks[index].mood, step: line.scene.isPoster ? count.swaps % 3 : 0)
        let unit = Double(size.width) / 1280
        let tall = Double(size.height) / unit
        let age: Double = moving ? time - blocks[index].start : 100
        let stage = AiryStage(painter: self, line: line, colors: colors, tall: tall, age: age, times: blocks[index].times, seed: index)
        var canvas = whole
        canvas.scaleBy(x: CGFloat(unit), y: CGFloat(unit))
        let isSolid = line.scene.isSolid
        // The looks in Looks.swift paint the ground and the background vocals themselves.
        let ownsGround: Bool = line.scene.paintsGround
        let ground: Color = line.scene.isPoster || ownsGround ? colors.dark : colors.main
        let wash = GraphicsContext.Shading.linearGradient(Gradient(colors: [colors.ground, colors.ground2]), startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: 1280, y: tall))
        let shading: GraphicsContext.Shading = line.scene.isPoster || ownsGround || isSolid ? .color(ground) : wash
        canvas.fill(Path(CGRect(x: -2, y: -2, width: 1284, height: tall + 4)), with: shading)
        if !ownsGround {
            EchoPainter(size: CGSize(width: 1280, height: tall), time: time, moving: moving, swell: 0.1 * force * count.punch,
                        color: line.scene.isPoster ? colors.main : (isSolid ? colors.soft : colors.tint), isAlone: false).paint(echoes, canvas)
        }
        // Everything breathes a little with the drum.
        let size: Double = 1 + 0.035 * force * count.punch + 0.05 * count.blast - 0.12 * count.tension - 0.3 * count.silence
        canvas.translateBy(x: 640, y: CGFloat(tall / 2))
        canvas.scaleBy(x: CGFloat(size), y: CGFloat(size))
        canvas.translateBy(x: -640, y: CGFloat(-tall / 2))
        switch line.scene {
        case .signal: stage.signal(canvas)
        case .card: stage.card(canvas)
        case .tiles: stage.tiles(canvas)
        case .ball: stage.ball(canvas)
        case .horizon: stage.horizon(canvas)
        case .quote: stage.quote(canvas)
        case .bars: stage.bars(canvas)
        case .bricks: stage.bricks(canvas)
        case .split: stage.split(canvas)
        case .snake: stage.snake(canvas)
        case .giant: stage.giant(canvas)
        case .badge: stage.badge(canvas)
        case .frames: stage.frames(canvas)
        case .film: stage.film(canvas)
        case .paper: stage.paper(canvas)
        case .tv: stage.tv(canvas)
        }
    }
}

struct AiryStage {
    let painter: WallPainter
    let line: AiryLine
    let colors: AiryColors
    let tall: Double
    let age: Double
    /// When each word is sung.
    let times: [Double]
    let seed: Int

    struct Place {
        var word: Int
        var x: Double
        var y: Double
    }
    enum Side { case left, middle, right }

    var clock: Double { painter.moving ? painter.count.flow : 0 }
    func band(_ number: Int) -> Double { painter.bands.isEmpty ? 0 : painter.bands[number % painter.bands.count] }

    // MARK: Words

    /// Wraps words into a box. The result has baselines, the middle of the whole text is at y.
    func wrap(_ words: Range<Int>, cap: Double, box: Double, x: Double, y: Double, _ side: Side) -> [Place] {
        let scale: Double = cap / line.height
        let space: Double = cap * 0.42
        var rows: [[(word: Int, x: Double)]] = [[]]
        var widths: [Double] = [0]
        for word in words {
            let width: Double = line.words[word].width * scale
            let start: Double = rows[rows.count - 1].isEmpty ? 0 : widths[rows.count - 1] + space
            if start > 0, start + width > box {
                rows.append([(word, 0)])
                widths.append(width)
            } else {
                rows[rows.count - 1].append((word, start))
                widths[rows.count - 1] = start + width
            }
        }
        let step: Double = cap * 1.55
        let top: Double = y - (Double(rows.count - 1) * step + cap) / 2 + cap
        var result: [Place] = []
        for (number, row) in rows.enumerated() {
            let shift: Double
            switch side {
            case .left: shift = x
            case .middle: shift = x - widths[number] / 2
            case .right: shift = x - widths[number]
            }
            for item in row { result.append(Place(word: item.word, x: shift + item.x, y: top + Double(number) * step)) }
        }
        return result
    }

    /// The biggest size at which the words fit into a number of rows.
    func fitting(_ words: Range<Int>, box: Double, rows: Int, most: Double) -> Double {
        var cap = most
        while cap > 14 {
            let places = wrap(words, cap: cap, box: box, x: 0, y: 0, .left)
            let used = Set(places.map(\.y)).count
            let widest: Double = words.map { line.words[$0].width * cap / line.height }.max() ?? 0
            if used <= rows, widest <= box { return cap }
            cap *= 0.92
        }
        return cap
    }

    func since(_ word: Int) -> Double { age - (times.isEmpty ? 0 : times[min(word, times.count - 1)]) }

    /// Letters come up out of nothing one after another, then do what their word means.
    func write(_ place: Place, cap: Double, _ color: Color, _ canvas: GraphicsContext, accent: Color? = nil, from height: Double = 0.45) {
        let word = line.words[place.word]
        let scale: Double = cap / line.height
        let age = since(place.word)
        for (number, letter) in word.letters.enumerated() {
            let own: Double = age - Double(number) * 0.022
            guard own > 0 else { break }
            let left: Double = 1 - slowing(own / 0.4)
            var spot = canvas
            spot.translateBy(x: CGFloat(place.x + letter.x * scale), y: CGFloat(place.y + left * cap * height))
            var opacity: Double = 1 - left
            if painter.moving, let mark = letter.mark {
                let half: Double = letter.width * scale / 2
                if let act = mark.act { opacity *= painter.strike(Pose.of(act, place: mark.place, of: mark.of, age: own - 0.4), half, cap, &spot) }
                if let icon = mark.icon { opacity *= painter.strike(Pose.of(icon, age: own - 0.4), half, cap, &spot) }
            }
            spot.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
            let ink: Color = letter.mark?.icon != nil ? (accent ?? color) : color
            painter.perform(letter.path, letter.mark, age: own - 0.4, half: letter.width / 2, height: line.height, ink, canvas.opacity * opacity, spot)
        }
    }

    func write(_ places: [Place], cap: Double, _ color: Color, _ canvas: GraphicsContext, accent: Color? = nil) {
        for place in places { write(place, cap: cap, color, canvas, accent: accent) }
    }

    // MARK: Scenes

    func oval(_ x: Double, _ y: Double, _ wide: Double, _ high: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - wide, y: y - high, width: wide * 2, height: high * 2))
    }
    func rounded(_ x: Double, _ y: Double, _ wide: Double, _ high: Double, _ corner: Double) -> Path {
        Path(roundedRect: CGRect(x: x - wide / 2, y: y - high / 2, width: wide, height: high), cornerRadius: CGFloat(corner), style: .continuous)
    }

    /// Small dots that drift upwards, the near ones faster.
    func dots(_ canvas: GraphicsContext, _ amount: Int) {
        for number in 0..<amount {
            let near: Double = chance(seed + number, 1)
            let way: Double = clock * (0.012 + near * 0.03) + chance(number, 2)
            let up: Double = way - way.rounded(.down)
            let x: Double = chance(number, 3) * 1280 + sin(clock * 0.5 + Double(number)) * 10
            let radius: Double = (2 + near * 9) * (1 + 0.5 * band(number))
            canvas.fill(oval(x, tall * (1.06 - up * 1.12), radius, radius), with: .color(number % 3 == 0 ? colors.main : colors.soft.opacity(0.7)))
        }
    }

    /// Two halves of the line with the sound itself between them.
    func signal(_ canvas: GraphicsContext) {
        let half = (line.words.count + 1) / 2
        let y: Double = tall * 0.5
        let cap: Double = min(fitting(0..<half, box: 400, rows: 2, most: 46), fitting(half..<line.words.count, box: 400, rows: 2, most: 46))
        let middle: Double = 640
        write(wrap(0..<half, cap: cap, box: 400, x: middle - 170, y: y, .right), cap: cap, .white, canvas)
        write(wrap(half..<line.words.count, cap: cap, box: 400, x: middle + 170, y: y, .left), cap: cap, .white, canvas)
        for number in -14...14 {
            let come: Double = slowing((age - Double(abs(number)) * 0.02) / 0.4)
            let level: Double = band(abs(number)) * (1 - Double(abs(number)) / 20)
            let high: Double = (4 + level * 120) * come
            canvas.fill(rounded(middle + Double(number) * 9.5, y, 3.6, high, 1.8), with: .color(.white))
        }
        let shade: Double = 1 - 0.25 * band(0)
        canvas.fill(oval(middle, y + 150, 130 * shade * slowing(age / 0.6), 11 * shade), with: .color(.black.opacity(0.16)))
    }

    /// The line on a card, with rims that spread on the beat.
    func card(_ canvas: GraphicsContext) {
        dots(canvas, 14)
        let y: Double = tall * 0.5
        let come: Double = max(springy(age / 0.5), 0.01)
        let cap = fitting(0..<line.words.count, box: 400, rows: 3, most: 44)
        var card = canvas
        card.translateBy(x: 640, y: CGFloat(y))
        card.scaleBy(x: CGFloat(come), y: CGFloat(come))
        card.translateBy(x: -640, y: CGFloat(-y))
        for rim in 1...3 {
            let out: Double = Double(rim) * (13 + 9 * band(0))
            card.stroke(rounded(640, y, 500 + out * 2, 250 + out * 2, 34 + out), with: .color(colors.soft.opacity(1 - Double(rim) * 0.22)), lineWidth: 1.6)
        }
        card.fill(rounded(640, y, 500, 250, 34), with: .color(colors.main))
        var inside = card
        inside.clip(to: rounded(640, y, 500, 250, 34))
        for number in 0..<3 {
            let turn: Double = clock * (0.25 + Double(number) * 0.1) + Double(number) * 2.2
            inside.fill(oval(640 + cos(turn) * 210, y + sin(turn * 1.3) * 100, 120, 92), with: .color(.white.opacity(0.09)))
        }
        write(wrap(0..<line.words.count, cap: cap, box: 400, x: 640, y: y, .middle), cap: cap, .white, card, accent: colors.tint)
    }

    /// The same card many times on a tilted table. They light up in turn.
    func tiles(_ canvas: GraphicsContext) {
        var table = canvas
        table.translateBy(x: 640, y: CGFloat(tall * 0.52))
        table.concatenate(CGAffineTransform(a: 0.97, b: 0.17, c: -0.42, d: 0.8, tx: 0, ty: 0))
        table.translateBy(x: CGFloat(-min(max(age, 0), 8) * 12), y: 0)
        let cap = fitting(0..<line.words.count, box: 240, rows: 2, most: 30)
        let lit = painter.count.count % 7
        for row in -2...2 {
            for column in -2...3 {
                let number = abs(row) + abs(column)
                let come: Double = slowing((age - Double(number) * 0.07) / 0.45)
                guard come > 0 else { continue }
                let x: Double = Double(column) * 350 + (row % 2 == 0 ? 0 : 175)
                let y: Double = Double(row) * 178 + (1 - come) * 90
                let isMiddle = row == 0 && column == 0
                let glows = isMiddle || (row + 2) * 6 + column + 2 == lit * 4 + 1
                var tile = table
                tile.opacity = come
                tile.stroke(rounded(x, y, 316, 144, 24), with: .color(colors.soft.opacity(0.6)), lineWidth: 1.4)
                tile.fill(rounded(x, y, 298, 126, 18), with: .color(glows ? colors.main : colors.tint))
                write(wrap(0..<line.words.count, cap: cap, box: 240, x: x, y: y, .middle), cap: cap, glows ? .white : colors.main.opacity(0.55), tile)
            }
        }
    }

    /// One word at a time, and what was sung collects below. There is no ball any more.
    func ball(_ canvas: GraphicsContext) {
        let last = line.words.count - 1
        let now: Int = min(max(times.lastIndex { $0 <= age } ?? 0, 0), last)
        let y: Double = tall * 0.47
        let cap = min(fitting(now..<(now + 1), box: 760, rows: 1, most: 104), 104)
        let places = wrap(now..<(now + 1), cap: cap, box: 2000, x: 640, y: y, .middle)
        write(places, cap: cap, .white, canvas, accent: colors.tint)
        guard now > 0 else { return }
        let small = fitting(0..<line.words.count, box: 620, rows: 2, most: 22)
        let sung = wrap(0..<line.words.count, cap: small, box: 620, x: 640, y: y + 130, .middle).filter { $0.word < now || now == last }
        write(sung, cap: small, .white.opacity(0.75), canvas)
    }

    /// The words stand on the horizon in front of a low sun, and throw long shadows.
    func horizon(_ canvas: GraphicsContext) {
        let floor: Double = tall * 0.62
        let rise: Double = slowing(age / 1.4)
        let radius: Double = 150 * (1 + 0.07 * band(0))
        var sky = canvas
        sky.clip(to: Path(CGRect(x: -100, y: -100, width: 1480, height: floor + 100)))
        sky.fill(oval(640, floor + 170 - rise * 190, radius * 1.45, radius * 1.45), with: .color(colors.tint.opacity(0.55)))
        sky.fill(oval(640, floor + 170 - rise * 190, radius, radius), with: .color(colors.tint))
        canvas.fill(Path(CGRect(x: -100, y: floor, width: 1480, height: tall)), with: .color(colors.tint.opacity(0.6)))
        for number in 0..<7 {
            let y: Double = floor + 24 + Double(number * number) * 6
            let wide: Double = (190 - Double(number) * 16) * (0.7 + 0.5 * band(number)) * rise
            canvas.fill(rounded(640 + sin(clock + Double(number)) * 14, y, wide, 3 + Double(number) * 0.8, 2), with: .color(.white.opacity(0.75)))
        }
        let cap = fitting(0..<line.words.count, box: 900, rows: 1, most: 96)
        for place in wrap(0..<line.words.count, cap: cap, box: 2000, x: 640, y: floor - cap / 2, .middle) {
            let word = line.words[place.word]
            let scale: Double = cap / line.height
            let own = since(place.word)
            guard own > 0 else { continue }
            // Each word drops and bounces once.
            let time: Double = own / 0.3
            let high: Double = time < 1 ? (1 - time * time) * 260 : abs(sin(min(time - 1, 1) * Double.pi)) * 26
            let seen: Double = min(own / 0.12, 1)
            var shadow = canvas
            shadow.translateBy(x: CGFloat(place.x + high * 0.5), y: CGFloat(floor))
            shadow.concatenate(CGAffineTransform(a: 1, b: 0, c: -0.75, d: -0.7, tx: 0, ty: 0))
            shadow.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
            shadow.opacity = seen * 0.28 * max(1 - high / 300, 0)
            for letter in word.letters {
                var spot = shadow
                spot.translateBy(x: CGFloat(letter.x), y: 0)
                spot.fill(letter.path, with: .color(colors.main))
            }
            for letter in word.letters {
                var spot = canvas
                spot.translateBy(x: CGFloat(place.x + letter.x * scale), y: CGFloat(floor - high))
                var opacity: Double = seen
                if painter.moving, let mark = letter.mark {
                    let half: Double = letter.width * scale / 2
                    if let act = mark.act { opacity *= painter.strike(Pose.of(act, place: mark.place, of: mark.of, age: own - 0.7), half, cap, &spot) }
                    if let icon = mark.icon { opacity *= painter.strike(Pose.of(icon, age: own - 0.7), half, cap, &spot) }
                }
                spot.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
                painter.perform(letter.path, letter.mark, age: own - 0.7, half: letter.width / 2, height: line.height, colors.main, opacity, spot)
            }
        }
    }

    /// Quiet book letters among drifting dots, with a line that draws itself.
    func quote(_ canvas: GraphicsContext) {
        dots(canvas, 26)
        let y: Double = tall * 0.49
        let cap = fitting(0..<line.words.count, box: 700, rows: 2, most: 50)
        let places = wrap(0..<line.words.count, cap: cap, box: 700, x: 640, y: y, .middle)
        write(places, cap: cap, colors.main, canvas)
        let bottom: Double = (places.map(\.y).max() ?? y) + cap * 0.8
        let long: Double = 110 * slowing((age - 0.3) / 1.1)
        var rule = Path()
        for step in 0...40 {
            let part: Double = Double(step) / 40 * 2 - 1
            let wave: Double = sin(part * 9 + clock * 2.4) * (2 + 7 * band(1))
            let point = CGPoint(x: 640 + part * long, y: bottom + wave)
            if step == 0 { rule.move(to: point) } else { rule.addLine(to: point) }
        }
        canvas.stroke(rule, with: .color(colors.soft), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
    }
}
