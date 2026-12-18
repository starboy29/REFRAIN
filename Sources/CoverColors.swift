import SwiftUI

/// A plain colour that can be measured and mixed, which SwiftUI's own Color can't.
struct Ink: Equatable, Sendable {
    var red: Double
    var green: Double
    var blue: Double

    static let white = Ink(red: 1, green: 1, blue: 1)
    var color: Color { Color(red: red, green: green, blue: blue) }
    var strongest: Double { max(red, green, blue) }
    var saturation: Double { strongest <= 0 ? 0 : (strongest - min(red, green, blue)) / strongest }

    /// How bright it looks to the eye, from 0 to 1.
    var brightness: Double {
        func linear(_ value: Double) -> Double { value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    func mixed(_ other: Ink, _ part: Double) -> Ink {
        Ink(red: red + (other.red - red) * part, green: green + (other.green - green) * part, blue: blue + (other.blue - blue) * part)
    }
    func times(_ amount: Double) -> Ink { Ink(red: red * amount, green: green * amount, blue: blue * amount) }
    func distance(_ other: Ink) -> Double {
        let r = red - other.red
        let g = green - other.green
        let b = blue - other.blue
        return r * r + g * g + b * b
    }

    /// The same colour, only as bright as needed. White is mixed in as a last resort.
    func lifted(to target: Double) -> Ink {
        if brightness >= target { return self }
        let full = strongest > 0.05 ? times(1 / strongest) : Ink(red: 0.6, green: 0.6, blue: 0.6)
        if full.brightness >= target {
            var low: Double = 0
            var high: Double = 1
            for _ in 0..<12 {
                let half = (low + high) / 2
                if full.times(half).brightness < target { low = half } else { high = half }
            }
            return full.times(high)
        }
        for step in 1...20 {
            let pale = full.mixed(.white, Double(step) / 20)
            if pale.brightness >= target { return pale }
        }
        return .white
    }

    func deepened(to target: Double) -> Ink {
        var amount: Double = 1
        while times(amount).brightness > target, amount > 0.02 { amount *= 0.94 }
        return times(amount)
    }

    /// The main colours of a picture, most common first.
    static func main(of pixels: [Ink]) -> [Ink] {
        guard !pixels.isEmpty else { return [] }
        var centres = [pixels[pixels.count / 2]]
        while centres.count < 6 {                // start from colours that are as different as possible
            var farthest = pixels[0]
            var best = -1.0
            for pixel in pixels {
                let gap = centres.map { pixel.distance($0) }.min() ?? 0
                if gap > best { best = gap; farthest = pixel }
            }
            centres.append(farthest)
        }
        var counts = [Int](repeating: 0, count: centres.count)
        for _ in 0..<8 {
            var sums = [Ink](repeating: Ink(red: 0, green: 0, blue: 0), count: centres.count)
            counts = [Int](repeating: 0, count: centres.count)
            for pixel in pixels {
                var nearest = 0
                var gap = Double.infinity
                for (index, centre) in centres.enumerated() {
                    let distance = pixel.distance(centre)
                    if distance < gap { gap = distance; nearest = index }
                }
                sums[nearest].red += pixel.red
                sums[nearest].green += pixel.green
                sums[nearest].blue += pixel.blue
                counts[nearest] += 1
            }
            for index in centres.indices where counts[index] > 0 {
                centres[index] = sums[index].times(1 / Double(counts[index]))
            }
        }
        let enough = Double(pixels.count) * 0.015
        return centres.indices
            .filter { Double(counts[$0]) > enough }
            .sorted { counts[$0] > counts[$1] }
            .map { centres[$0] }
    }
}

extension Ink {
    init(hue: Double, saturation: Double, value: Double) {
        let turn: Double = (hue - hue.rounded(.down)) * 6
        func part(_ shift: Double) -> Double {
            let place: Double = (turn + shift).truncatingRemainder(dividingBy: 6)
            let pure: Double = min(max(abs(place - 3) - 1, 0), 1)
            return value * (1 - saturation + saturation * pure)
        }
        self.init(red: part(0), green: part(4), blue: part(2))
    }

    /// Once around the colour circle is 1.
    var hue: Double {
        let least: Double = min(red, green, blue)
        let range: Double = strongest - least
        guard range > 0.0001 else { return 0 }
        let sixth: Double
        if strongest == red { sixth = (green - blue) / range } else if strongest == green { sixth = 2 + (blue - red) / range } else { sixth = 4 + (red - green) / range }
        let turn: Double = sixth / 6
        return turn - turn.rounded(.down)
    }
}

extension Array where Element == Ink {
    /// Pale and grey covers give strong colours too. The hues stay those of the photo, as far as it has any.
    /// - Parameter seed: decides the hue for covers without any colour, always the same one for a song
    func vivid(seed: Int) -> [Ink] {
        let power: Double = map { $0.saturation * Swift.min($0.strongest / 0.6, 1) }.max() ?? 0
        if isEmpty || power >= 0.42 { return self }
        func gap(_ a: Double, _ b: Double) -> Double {
            let apart: Double = abs(a - b)
            return Swift.min(apart, 1 - apart)
        }
        var hues: [Double] = []
        let tinted = filter { $0.saturation > 0.07 && $0.strongest > 0.25 }.sorted { $0.saturation > $1.saturation }
        for ink in tinted where hues.count < 3 && !hues.contains(where: { gap($0, ink.hue) < 0.07 }) { hues.append(ink.hue) }
        if hues.isEmpty { hues = [Double(seed % 12) / 12] }
        // Partners that go well with the first one, until there are three.
        for shift in [0.42, 0.11, 0.6, 0.25] where hues.count < 3 {
            let next: Double = hues[0] + shift - (hues[0] + shift).rounded(.down)
            if !hues.contains(where: { gap($0, next) < 0.07 }) { hues.append(next) }
        }
        let values: [Double] = [0.96, 0.9, 0.94]
        let strong: [Ink] = zip(hues, values).map { Ink(hue: $0.0, saturation: 0.8, value: $0.1) }
        return strong + [Ink(red: 0.97, green: 0.95, blue: 0.92)]
    }

    /// The colours of a cover (most common first) that people would name when they look at it, the clearest one first.
    /// Nearly black and grey parts don't count, however colourful the numbers behind them are. Empty for a grey cover.
    var striking: [Ink] {
        let rated: [(ink: Ink, score: Double)] = enumerated().map { rank, ink in
            let seen: Double = Swift.min(Swift.max((ink.strongest - 0.22) / 0.4, 0), 1)
            let common: Double = 1 / (1 + 0.25 * Double(rank))
            return (ink, ink.saturation * seen * common)
        }
        return rated.filter { $0.score > 0.05 && $0.ink.saturation > 0.14 }.sorted { $0.score > $1.score }.map(\.ink)
    }
}

extension Mood {
    /// Which of the cover's own colours suits the feeling best. Nil when any of them will do.
    func choice(of inks: [Ink]) -> Ink? {
        func warmth(_ ink: Ink) -> Double { (ink.red - ink.blue) / Swift.max(ink.strongest, 0.1) }
        switch self {
        case .plain: return nil
        case .love, .angry: return inks.max { warmth($0) < warmth($1) }
        case .sad, .calm: return inks.min { warmth($0) < warmth($1) }
        case .happy: return inks.max { $0.brightness * (0.4 + $0.saturation) < $1.brightness * (0.4 + $1.saturation) }
        case .dark: return inks.min { $0.brightness < $1.brightness }
        }
    }

    /// Makes a colour of the cover richer or softer. Its hue stays what it is in the photo.
    func shade(_ ink: Ink) -> Ink {
        let rich: Double
        switch self {
        case .plain, .love: rich = 1
        case .happy: rich = 1.15
        case .angry: rich = 1.25
        case .sad: rich = 0.68
        case .calm: rich = 0.85
        case .dark: rich = 0.8
        }
        let grey: Double = (ink.red + ink.green + ink.blue) / 3
        func part(_ value: Double) -> Double { Swift.min(Swift.max(grey + (value - grey) * rich, 0), 1) }
        return Ink(red: part(ink.red), green: part(ink.green), blue: part(ink.blue))
    }

    /// How bright a background it wants, compared with normal.
    var daylight: Double {
        switch self {
        case .happy: return 1.3
        case .sad: return 0.7
        case .angry: return 0.85
        default: return 1
        }
    }
}

/// Everything the Words look paints with, taken from the cover. Scenes take turns using its main colours as the background.
struct WallColors {
    let ground: Color
    let glow: Color
    let shape: Color
    let light: Color
    let middle: Color
    let soft: Color
    let accent: Color
    let mixed: [Color]

    private static let plain = [Ink(red: 0.05, green: 0.16, blue: 0.2), Ink(red: 0.31, green: 0.65, blue: 0.59),
                                Ink(red: 0.95, green: 0.76, blue: 0.31), Ink(red: 0.96, green: 0.94, blue: 0.89)]

    /// - Parameter step: 0, 1 or 2. On the beat the background moves on to another colour of the cover, just as dark as before.
    init(cover: [Ink], scene: Int, mood: Mood = .plain, part: SongPart = .plain, step: Int = 0) {
        let inks = cover.isEmpty ? Self.plain : cover
        // All colours come from the cover. The feeling of a line only decides which of them lead, and how rich they are.
        let source = mood.choice(of: Array(inks.prefix(4))) ?? inks[scene % min(3, inks.count)]
        // A chorus is brighter than a verse.
        let depth: Double = part == .chorus ? 0.085 : (part == .verse ? 0.045 : 0.06)
        let level: Double = mood == .dark ? 0.02 : depth * mood.daylight
        var base = mood.shade(source).deepened(to: level)
        if step > 0 {
            let choices = inks.striking.filter { $0.distance(source) > 0.04 }
            if choices.isEmpty {
                base = mood.shade(source).deepened(to: level * (step == 1 ? 0.5 : 1.4))          // only one colour, so it gets darker and lighter
            } else {
                base = mood.shade(choices[(step - 1) % choices.count]).deepened(to: level)
            }
        }
        if base.brightness < 0.004 { base = base.mixed(Ink(red: 0.07, green: 0.07, blue: 0.08), 0.25) }

        var others = inks.filter { $0.distance(source) > 0.004 }
        if others.isEmpty { others = inks }
        func contrast(_ ink: Ink) -> Double { ink.distance(base) * (0.4 + ink.saturation) }
        let second = others.max { contrast($0) < contrast($1) } ?? source
        let remaining = others.filter { $0 != second }
        let named = inks.striking.filter { $0 != second }
        let third = mood.choice(of: Array(named.prefix(3))) ?? named.first ?? remaining.first ?? second
        let brightest = inks.max { $0.brightness < $1.brightness } ?? .white

        // Words must stand out from the background, whatever the cover looks like.
        let floor: Double = (base.brightness + 0.05) * 3.4 - 0.05
        let middleInk = mood.shade(second).lifted(to: max(0.24, floor))
        let accentInk = mood.shade(third).lifted(to: max(0.28, floor))
        let lightInk = brightest.lifted(to: 0.82)

        ground = base.color
        glow = base.mixed(middleInk, part == .chorus ? 0.22 : 0.14).color
        shape = base.mixed(middleInk, part == .chorus ? 0.42 : (part == .verse ? 0.3 : 0.36)).color
        light = lightInk.color
        middle = middleInk.color
        soft = middleInk.mixed(.white, 0.45).color
        accent = accentInk.color
        mixed = [accentInk, middleInk, lightInk].map(\.color) + others.prefix(2).map { $0.lifted(to: max(0.3, floor)).color }
    }

    /// The three word colours move on by one or two places. All of them are readable on the same background.
    init(swapped colors: WallColors, _ step: Int) {
        ground = colors.ground
        glow = colors.glow
        shape = colors.shape
        let isFirst = step == 1
        light = isFirst ? colors.accent : colors.middle
        middle = isFirst ? colors.light : colors.accent
        accent = isFirst ? colors.middle : colors.light
        soft = colors.soft
        mixed = colors.mixed
    }

    /// Turned inside out for the big moment: dark words on the brightest colour of the song.
    init(turned colors: WallColors) {
        ground = colors.middle
        glow = colors.soft
        shape = colors.soft
        light = colors.ground
        middle = colors.ground
        soft = colors.ground
        accent = colors.ground
        mixed = [colors.ground]
    }

    func color(_ ink: WordInk, _ letter: Int) -> Color {
        switch ink {
        case .light: return light
        case .middle: return middle
        case .soft: return soft
        case .accent: return accent
        case .mixed: return mixed[letter % mixed.count]
        }
    }
}
