import Foundation
import NaturalLanguage
import SwiftUI

// Words that show what they mean. Some have a letter that becomes a little flat picture: the O of "moon" is a moon.
// Others act: "cold" shivers and the letters of "fall" drop. Acts.swift adds the trails, the glow and the broken pieces.

enum WallIcon {
    case heart, moon, sun, star, flame, drop, tower, eye, globe, disc, coin, wheel, clock, flower, ghost
    case snowflake, bolt, house, glass, bulb, hourglass, mountain, skull, smile, note
}

enum WordAct {
    case shiver, fall, fade, beat, rise, flicker, run, spin, split, grow, shrink, wave, sleep, jump, leave
    case haunt, love, echo, burn, fly, drip, sink, cut, glitch, mirror, hollow, shout, shine, weigh, explode, vanish, flip, sway
    case strike, spikes, limp, droop, search, wander, jail, depart, forget, nod
    case haze, embers, twinkle, storm, impact, blown, slowmo, loop, hush, gleam, crown, join
}

/// What is special about one letter, and its place in its word.
struct LetterMark {
    var icon: WallIcon?
    var act: WordAct?
    var place: Int
    var of: Int
    /// Where the letter starts in its word and how long the word is, in the size of the outlines.
    var left: Double = 0
    var long: Double = 0
    var isLast = false
}

/// What a whole word does.
struct WordMark {
    var icon: WallIcon?
    var letter = 0
    var act: WordAct?
}

enum Pictures {
    static func isMostlyEnglish(_ text: String) -> Bool {
        NLLanguageRecognizer.dominantLanguage(for: text) == .english
    }

    /// The picture, the letters it can stand for, and the words it fits. A word without such a letter stays as it is.
    private static let pictures: [(WallIcon, String, String)] = [
        (.heart, "O", "love lover beloved adore romance devotion affection"),
        (.moon, "O", "moon moonlight moonlit honeymoon tomorrow"),
        (.sun, "O", "morning glow golden hot outside horizon"),
        (.sun, "U", "sun sunshine summer sunlight sunrise sunset"),
        (.star, "A", "star starlight starry galaxy space starboy superstar fame"),
        (.flame, "I", "fire ignite wildfire firework inferno"),
        (.drop, "I", "rain river raining drip"),
        (.drop, "A", "tear teardrop water"),
        (.drop, "O", "storm flood ocean pool"),
        (.tower, "I", "city building skyline"),
        (.eye, "O", "look"),
        (.globe, "O", "world global whole"),
        (.disc, "O", "song record radio disco melody"),
        (.coin, "O", "money gold dollar fortune"),
        (.wheel, "O", "road motor motorcycle drove roll"),
        (.clock, "O", "clock hour moment"),
        (.hourglass, "I", "time midnight waiting minute lifetime"),
        (.flower, "O", "flower rose blossom bloom"),
        (.ghost, "O", "ghost soul phantom"),
        (.snowflake, "O", "snow cold frozen"),
        (.bolt, "I", "lightning electric"),
        (.house, "O", "home house hometown"),
        (.glass, "I", "wine drink drinking"),
        (.bulb, "I", "light bright shine idea blinding"),
        (.mountain, "A", "mountain"),
        (.skull, "O", "bones poison monster"),
        (.smile, "O", "joy enjoy joke"),
        (.note, "I", "music sing")
    ]

    private static let acts: [(WordAct, String)] = [
        (.storm, "storm storms thunder thunderstorm lightning rage"),
        (.impact, "gun guns shoot shooting shot shots bullet bullets trigger"),
        (.crown, "king queen crown royal royalty prince princess"),
        (.gleam, "money cash rich gold golden diamond diamonds dollar dollars wealth"),
        (.haze, "hot heat summer sun sunny desert sweat sweating sweaty"),
        (.embers, "ash ashes ember embers spark sparks smoke smoking smoldering"),
        (.twinkle, "star stars starry starlight twinkle twinkling galaxy night nights moonlight"),
        (.blown, "wind winds blow blowing blew breeze leaves"),
        (.slowmo, "slow slowly wait waiting"),
        (.loop, "forever endless always infinity eternity eternal"),
        (.hush, "quiet silent silence hush"),
        (.join, "together unite united union"),
        (.strike, "no not nope none"),
        (.spikes, "hate hated hatred enemy"),
        (.limp, "dead die died dying death"),
        (.droop, "sad sadness sorrow misery"),
        (.search, "dark darkness darker midnight"),
        (.wander, "lost wander wandering astray"),
        (.jail, "trapped trap prison prisoner cage caged locked chains chained"),
        (.depart, "goodbye bye leave leaving farewell"),
        (.forget, "forget forgot forgotten forgetting"),
        (.nod, "tired exhausted sleepy weary"),
        (.haunt, "ghost phantom spirit haunt haunted haunting shadow soul"),
        (.love, "love lover beloved adore romance devotion affection darling"),
        (.echo, "echo repeat replay rewind again"),
        (.burn, "fire burn burning flame wildfire ignite inferno hell"),
        (.fly, "fly flying flew wings bird angel heaven"),
        (.drip, "cry crying cried tears tear rain raining drip melt melting bleed bleeding blood sweat"),
        (.sink, "drown drowning sink sinking underwater ocean sea water"),
        (.cut, "cut knife slice wound scar hurt pain"),
        (.glitch, "lie lies liar fake electric lightning crazy insane robot machine static error"),
        (.mirror, "mirror reflection reflect twin"),
        (.hollow, "empty hollow nothing nobody nowhere"),
        (.shout, "scream screaming shout shouting yell loud louder"),
        (.shine, "shine shining bright light gold golden diamond glitter silver blinding"),
        (.weigh, "heavy weight stone gravity"),
        (.explode, "explode explosion bomb boom blast"),
        (.vanish, "disappear gone vanish invisible dust ashes"),
        (.flip, "upside flip reverse backwards"),
        (.sway, "drunk dizzy blurry blurred hazy"),
        (.shiver, "cold freeze freezing shake shaking shiver tremble scared afraid nervous ring ringing call calling phone winter ice"),
        (.fall, "fall fallen fell drop crash collapse heavy trip"),
        (.fade, "fade disappear gone vanish invisible smoke memory memories"),
        (.beat, "heart heartbeat alive pulse kiss"),
        (.rise, "rise high higher fly sky climb float heaven wings balloon above angel"),
        (.flicker, "fire burn burning flame light bright blinding neon electric lightning candle spark glow"),
        (.run, "run running fast race drive ride chase hurry speed driving"),
        (.spin, "turn spin dizzy roll round around spinning crazy"),
        (.split, "break broke broken shatter shattered pieces crack apart tear divorce heartbreak"),
        (.grow, "big loud scream shout louder explode huge bigger power strong"),
        (.shrink, "small little lonely tiny alone quiet whisper"),
        (.wave, "dance dancing ocean sea wave water swim river drown flow summer party dancer"),
        (.sleep, "dream sleep dreaming lullaby"),
        (.jump, "jump hop bounce happy"),
        (.leave, "distance far away")
    ]

    private static let iconOf: [String: (WallIcon, Character)] = {
        var result: [String: (WallIcon, Character)] = [:]
        for (icon, letter, words) in pictures {
            for word in words.split(separator: " ") { result[String(word)] = (icon, Character(letter)) }
        }
        return result
    }()

    private static let actOf: [String: WordAct] = {
        var result: [String: WordAct] = [:]
        for (act, words) in acts {
            for word in words.split(separator: " ") where result[String(word)] == nil { result[String(word)] = act }
        }
        return result
    }()

    /// "lovin" could be "loving", "love" or "lov".
    private static func forms(_ word: String) -> [String] {
        var result = [word]
        func add(_ ending: String, _ others: [String]) {
            guard word.hasSuffix(ending), word.count - ending.count >= 3 else { return }
            let stem = String(word.dropLast(ending.count))
            result += others.map { stem + $0 }
            // "running" has the n twice
            if let last = stem.last, stem.dropLast().last == last, ending.count > 1 { result.append(String(stem.dropLast())) }
        }
        add("ing", ["", "e"])
        add("in", ["ing", "", "e"])
        add("ies", ["y"])
        add("es", ["", "e"])
        add("s", [""])
        add("ed", ["", "e"])
        add("er", ["", "e"])
        return result
    }

    /// The marks of a line, by the position of the word. At most three pictures a line, so that it stays readable.
    static func find(_ line: [String], english: Bool, most: Int = 2) -> [Int: WordMark] {
        guard english else { return [:] }
        var result: [Int: WordMark] = [:]
        var shown = 0
        var acting: Set<WordAct> = []          // more than one or two kinds of acting in a line are a mess
        for (index, word) in line.enumerated() where word.count > 2 || word == "no" {
            let options = forms(word)
            var mark = WordMark()
            if let act = options.compactMap({ actOf[$0] }).first, acting.count < most || acting.contains(act),
               act != .strike || !acting.contains(act) {          // "no" comes so often that only the first one in a line does it
                acting.insert(act)
                mark.act = act
            }
            if shown < 3, let (icon, letter) = options.compactMap({ iconOf[$0] }).first,
               let place = Array(word.uppercased()).lastIndex(of: letter) {
                mark.icon = icon
                mark.letter = place
                shown += 1
            }
            if mark.icon != nil || mark.act != nil { result[index] = mark }
        }
        return result
    }
}

// MARK: Drawings

/// The pictures as plain outlines in one colour. One unit is the height of a letter, zero is its middle, and y points down.
enum IconShapes {
    typealias Rings = [[CGPoint]]

    /// - Parameter height: how tall a capital letter is. The result stands on the line like one.
    static func path(_ icon: WallIcon, height: Double) -> (path: Path, width: Double) {
        let rings = drawing(icon)
        var path = Path()
        var left: Double = 0
        var right: Double = 0
        for ring in rings {
            for point in ring {
                left = min(left, Double(point.x))
                right = max(right, Double(point.x))
            }
        }
        let size: Double = height * 1.08
        for ring in rings {
            for (number, point) in ring.enumerated() {
                let spot = CGPoint(x: (Double(point.x) - left) * size, y: Double(point.y) * size - height / 2)
                if number == 0 { path.move(to: spot) } else { path.addLine(to: spot) }
            }
            path.closeSubpath()
        }
        return (path, (right - left) * size)
    }

    private static func drawing(_ icon: WallIcon) -> Rings {
        switch icon {
        case .heart: return heart()
        case .moon: return join(disc(0, 0, 0.5), hole(disc(-0.16, -0.17, 0.12)), hole(disc(0.2, 0.06, 0.085)), hole(disc(-0.08, 0.25, 0.065)))
        case .sun: return join(disc(0, 0, 0.27), rays(8, 0.36, 0.52, 0.09))
        case .star: return star(5, 0.25, 0.58)
        case .flame: return join(blob(0.04, -0.56, 0.16, -0.26, 0.31, 0.04, 0.27, 0.36, 0, 0.5, -0.27, 0.36, -0.31, 0.08, -0.19, -0.14, -0.09, -0.04, -0.06, -0.3), hole(tear(0, 0.26, 0.11, 0.17)))
        case .drop: return join(tear(0, 0, 0.33, 0.54), hole(blob(-0.2, 0.2, -0.14, 0.32, -0.03, 0.4, -0.08, 0.42, -0.2, 0.35)))
        case .tower: return join(shape(-0.22, 0.5, -0.22, -0.2, -0.11, -0.2, -0.11, -0.38, -0.03, -0.38, -0.03, -0.6, 0.03, -0.6, 0.03, -0.38, 0.11, -0.38, 0.11, -0.2, 0.22, -0.2, 0.22, 0.5), hole(box(-0.13, -0.1, 0.09, 0.11)), hole(box(0.04, -0.1, 0.09, 0.11)), hole(box(-0.13, 0.1, 0.09, 0.11)), hole(box(0.04, 0.1, 0.09, 0.11)), hole(box(-0.13, 0.3, 0.09, 0.11)))
        case .eye: return join(blob(-0.62, 0, -0.34, -0.25, 0, -0.35, 0.34, -0.25, 0.62, 0, 0.34, 0.25, 0, 0.35, -0.34, 0.25), hole(disc(0, 0, 0.23)), disc(0, 0, 0.13))
        case .globe: return join(disc(0, 0, 0.5), hole(blob(-0.3, -0.26, -0.08, -0.36, 0.02, -0.2, -0.1, -0.06, -0.16, 0.08, -0.3, -0.02)), hole(blob(0.14, -0.14, 0.34, -0.2, 0.4, 0.02, 0.28, 0.22, 0.16, 0.1)), hole(blob(-0.16, 0.2, 0.02, 0.18, 0.04, 0.32, -0.1, 0.4)))
        case .disc: return join(disc(0, 0, 0.5), hole(disc(0, 0, 0.23)), disc(0, 0, 0.17), hole(disc(0, 0, 0.05)))
        case .coin: return join(disc(0, 0, 0.5), hole(disc(0, 0, 0.41)), disc(0, 0, 0.35), hole(box(-0.05, -0.19, 0.1, 0.38)))
        case .wheel: return join(disc(0, 0, 0.5), hole(disc(0, 0, 0.36)), rays(6, 0.04, 0.38, 0.07), disc(0, 0, 0.12))
        case .clock: return join(disc(0, 0, 0.5), hole(disc(0, 0, 0.4)), bar(0, 0.03, 0, -0.29, 0.09), bar(-0.02, -0.01, 0.2, 0.11, 0.09))
        case .flower: return join(petals(6, 0.31, 0.2), hole(disc(0, 0, 0.11)))
        case .ghost: return join(shape(-0.4, 0.5, -0.4, -0.1, -0.37, -0.27, -0.28, -0.41, -0.15, -0.49, 0, -0.52, 0.15, -0.49, 0.28, -0.41, 0.37, -0.27, 0.4, -0.1, 0.4, 0.5, 0.27, 0.36, 0.135, 0.5, 0, 0.36, -0.135, 0.5, -0.27, 0.36), hole(disc(-0.15, -0.12, 0.08)), hole(disc(0.15, -0.12, 0.08)))
        case .snowflake: return join(rays(6, 0, 0.54, 0.09), barbs(6, 0.28, 0.17, 0.075))
        case .bolt: return shape(0.13, -0.55, -0.25, 0.08, -0.03, 0.08, -0.13, 0.55, 0.25, -0.12, 0.03, -0.12)
        case .house: return join(shape(0, -0.54, 0.52, -0.04, 0.38, -0.04, 0.38, 0.5, -0.38, 0.5, -0.38, -0.04, -0.52, -0.04), hole(box(-0.1, 0.14, 0.2, 0.36)))
        case .glass: return shape(-0.24, -0.5, 0.24, -0.5, 0.23, -0.2, 0.15, -0.02, 0.04, 0.06, 0.04, 0.42, 0.18, 0.46, 0.18, 0.5, -0.18, 0.5, -0.18, 0.46, -0.04, 0.42, -0.04, 0.06, -0.15, -0.02, -0.23, -0.2)
        case .bulb: return join(blob(0, -0.54, 0.2, -0.48, 0.3, -0.28, 0.24, -0.08, 0.13, 0.1, 0.12, 0.2, -0.12, 0.2, -0.13, 0.1, -0.24, -0.08, -0.3, -0.28, -0.2, -0.48), box(-0.13, 0.25, 0.26, 0.08), box(-0.1, 0.37, 0.2, 0.08), box(-0.05, 0.48, 0.1, 0.05))
        case .hourglass: return shape(-0.27, -0.52, 0.27, -0.52, 0.27, -0.42, 0.22, -0.42, 0.2, -0.22, 0.045, 0, 0.2, 0.22, 0.22, 0.42, 0.27, 0.42, 0.27, 0.52, -0.27, 0.52, -0.27, 0.42, -0.22, 0.42, -0.2, 0.22, -0.045, 0, -0.2, -0.22, -0.22, -0.42, -0.27, -0.42)
        case .mountain: return join(shape(0, -0.55, 0.52, 0.5, -0.52, 0.5), hole(shape(-0.15, -0.14, -0.06, -0.06, 0, -0.14, 0.06, -0.06, 0.15, -0.14, 0.185, -0.07, 0.07, 0.05, 0, -0.03, -0.07, 0.05, -0.185, -0.07)))
        case .skull: return join(disc(0, -0.1, 0.42), box(-0.24, 0.16, 0.48, 0.34), hole(disc(-0.17, -0.08, 0.11)), hole(disc(0.17, -0.08, 0.11)), hole(shape(0, 0.06, 0.06, 0.17, -0.06, 0.17)), hole(box(-0.11, 0.34, 0.05, 0.16)), hole(box(0.06, 0.34, 0.05, 0.16)))
        case .smile: return join(disc(0, 0, 0.5), hole(disc(-0.17, -0.12, 0.07)), hole(disc(0.17, -0.12, 0.07)), hole(blob(-0.28, 0.1, 0, 0.17, 0.28, 0.1, 0.2, 0.27, 0, 0.35, -0.2, 0.27)))
        case .note: return join(oval(-0.11, 0.36, 0.2, 0.15), box(0, -0.52, 0.09, 0.88), blob(0.05, -0.52, 0.2, -0.34, 0.3, -0.12, 0.22, 0.04, 0.2, -0.14, 0.05, -0.27))
        }
    }

    // MARK: Tools

    private static func join(_ parts: Rings...) -> Rings { parts.flatMap { $0 } }

    /// Runs the other way round, which cuts it out of whatever is below.
    private static func hole(_ rings: Rings) -> Rings { rings.map { $0.reversed() } }

    private static func solid(_ ring: [CGPoint]) -> Rings { [Outline.area(ring) < 0 ? ring.reversed() : ring] }

    private static func pairs(_ numbers: [Double]) -> [CGPoint] {
        stride(from: 0, to: numbers.count - 1, by: 2).map { CGPoint(x: numbers[$0], y: numbers[$0 + 1]) }
    }

    private static func shape(_ numbers: Double...) -> Rings { solid(pairs(numbers)) }

    /// A soft closed line through the points.
    private static func blob(_ numbers: Double...) -> Rings {
        let points = pairs(numbers)
        let count = points.count
        var ring: [CGPoint] = []
        for index in 0..<count {
            let a = points[(index + count - 1) % count]
            let b = points[index]
            let c = points[(index + 1) % count]
            let d = points[(index + 2) % count]
            for step in 0..<8 {
                let t: Double = Double(step) / 8
                ring.append(CGPoint(x: soft(Double(a.x), Double(b.x), Double(c.x), Double(d.x), t),
                                    y: soft(Double(a.y), Double(b.y), Double(c.y), Double(d.y), t)))
            }
        }
        return solid(ring)
    }

    private static func soft(_ a: Double, _ b: Double, _ c: Double, _ d: Double, _ t: Double) -> Double {
        let one: Double = (c - a) * t
        let two: Double = (2 * a - 5 * b + 4 * c - d) * t * t
        let three: Double = (3 * b - a - 3 * c + d) * t * t * t
        return b + 0.5 * (one + two + three)
    }

    private static func oval(_ x: Double, _ y: Double, _ wide: Double, _ tall: Double) -> Rings {
        solid((0..<44).map { number in
            let angle: Double = Double(number) / 44 * 2 * Double.pi
            return CGPoint(x: x + cos(angle) * wide, y: y + sin(angle) * tall)
        })
    }

    private static func disc(_ x: Double, _ y: Double, _ radius: Double) -> Rings { oval(x, y, radius, radius) }

    private static func box(_ x: Double, _ y: Double, _ wide: Double, _ tall: Double) -> Rings {
        shape(x, y, x + wide, y, x + wide, y + tall, x, y + tall)
    }

    private static func bar(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ thick: Double) -> Rings {
        let long: Double = max(((x2 - x1) * (x2 - x1) + (y2 - y1) * (y2 - y1)).squareRoot(), 0.001)
        let sideX: Double = -(y2 - y1) / long * thick / 2
        let sideY: Double = (x2 - x1) / long * thick / 2
        return shape(x1 + sideX, y1 + sideY, x2 + sideX, y2 + sideY, x2 - sideX, y2 - sideY, x1 - sideX, y1 - sideY)
    }

    private static func tear(_ x: Double, _ y: Double, _ wide: Double, _ tall: Double) -> Rings {
        solid((0..<48).map { number in
            let angle: Double = Double(number) / 48 * 2 * Double.pi
            let narrow: Double = pow(sin(angle / 2), 1.6)
            return CGPoint(x: x + sin(angle) * narrow * wide * 1.35, y: y - cos(angle) * tall)
        })
    }

    private static func heart() -> Rings {
        solid((0..<60).map { number in
            let angle: Double = Double(number) / 60 * 2 * Double.pi
            let x: Double = pow(sin(angle), 3) * 0.56
            let y: Double = 13 * cos(angle) - 5 * cos(2 * angle) - 2 * cos(3 * angle) - cos(4 * angle)
            return CGPoint(x: x, y: -(y + 2.5) / 28)
        })
    }

    private static func star(_ corners: Int, _ inner: Double, _ outer: Double) -> Rings {
        solid((0..<(corners * 2)).map { number in
            let angle: Double = Double(number) / Double(corners) * Double.pi - Double.pi / 2
            let far: Double = number % 2 == 0 ? outer : inner
            return CGPoint(x: cos(angle) * far, y: sin(angle) * far + 0.04)
        })
    }

    private static func rays(_ count: Int, _ from: Double, _ to: Double, _ thick: Double) -> Rings {
        (0..<count).flatMap { number -> Rings in
            let angle: Double = Double(number) / Double(count) * 2 * Double.pi - Double.pi / 2
            return bar(cos(angle) * from, sin(angle) * from, cos(angle) * to, sin(angle) * to, thick)
        }
    }

    private static func petals(_ count: Int, _ far: Double, _ radius: Double) -> Rings {
        (0..<count).flatMap { number -> Rings in
            let angle: Double = Double(number) / Double(count) * 2 * Double.pi
            return disc(cos(angle) * far, sin(angle) * far, radius)
        }
    }

    /// The small branches of a snowflake.
    private static func barbs(_ count: Int, _ far: Double, _ long: Double, _ thick: Double) -> Rings {
        (0..<count).flatMap { number -> Rings in
            let angle: Double = Double(number) / Double(count) * 2 * Double.pi - Double.pi / 2
            let x: Double = cos(angle) * far
            let y: Double = sin(angle) * far
            return join(bar(x, y, x + cos(angle + 0.8) * long, y + sin(angle + 0.8) * long, thick),
                        bar(x, y, x + cos(angle - 0.8) * long, y + sin(angle - 0.8) * long, thick))
        }
    }
}

// MARK: Acting

/// How a letter is moved, measured in its own height and turned around its own middle.
struct Pose {
    var x: Double = 0
    var y: Double = 0
    var turn: Double = 0
    var lean: Double = 0
    var wide: Double = 1
    var tall: Double = 1
    var opacity: Double = 1

    private static func ease(_ value: Double) -> Double {
        let x = min(max(value, 0), 1)
        return x * x * (3 - 2 * x)
    }

    /// - Parameter age: seconds since the letter came to rest
    static func of(_ act: WordAct, place: Int, of count: Int, age: Double) -> Pose {
        var pose = Pose()
        guard age > 0 else { return pose }
        let i = Double(place)
        let n = Double(max(count, 1))
        let begun: Double = ease(age / 0.4)
        switch act {
        case .shiver:
            pose.x = sin(age * 62 + i * 2) * 0.014 * begun
            pose.y = cos(age * 55 + i * 3) * 0.011 * begun
        case .fall:
            // Long enough to read, then each letter tips over and drops, and lands again from above.
            let time: Double = age - 0.35 - i * 0.07
            if time <= 0 { break }
            let side: Double = place % 2 == 0 ? 1 : -1
            if time < 0.6 {
                let part: Double = time / 0.6
                pose.y = 2.6 * part * part
                pose.turn = side * 0.9 * part * part
                pose.opacity = 1 - ease((part - 0.6) / 0.4)
            } else if time < 1.0 {
                let part: Double = (time - 0.6) / 0.4
                pose.y = -1.8 * (1 - part * part)
                pose.opacity = ease(part / 0.5)
            } else {
                let after: Double = time - 1.0
                pose.y = -0.16 * abs(sin(after * 9)) * exp(-after * 5)
            }
        case .haunt:
            pose.x = sin(age * 1.5) * 0.28 * begun
            pose.y = (sin(age * 2.3 - i * 0.4) * 0.08 - 0.04) * begun
            pose.opacity = 1 - 0.5 * begun
        case .love:
            // The whole word opens up around its middle and breathes.
            let size: Double = 0.1 * ease(age / 1.2) + 0.03 * sin(age * 1.8) * ease((age - 1) / 1)
            pose.wide = 1 + size
            pose.tall = 1 + size
            pose.x = (i - (n - 1) / 2) * 0.62 * size
        case .echo, .burn, .drip, .mirror, .hollow, .shine, .explode, .vanish, .glitch, .cut, .sway, .strike, .search, .jail, .forget:
            break
        case .haze, .embers, .twinkle, .storm, .impact, .blown, .loop, .gleam, .crown:
            break
        case .spikes:
            pose.x = (i - (n - 1) / 2) * 0.12 * ease((age - 0.1) / 0.2)
        case .limp:
            let part: Double = ease((age - 0.3 - i * 0.2) / 0.6)
            pose.turn = (place % 2 == 0 ? 0.28 : -0.28) * part
            pose.y = 0.12 * part
            pose.opacity = 1 - 0.3 * part
        case .droop:
            let part: Double = ease((age - 0.1) / 1.4)
            let side: Double = n > 1 ? (i - (n - 1) / 2) / ((n - 1) / 2) : 0
            pose.y = (0.3 * (1 - side * side) + 0.02 * sin(age * 1.4)) * part
            pose.turn = -0.18 * side * part
            pose.tall = 1 + 0.12 * (1 - abs(side)) * part
        case .wander:
            let part: Double = ease((age - 0.2) / 0.9) * (1 - ease((age - 2.4) / 0.9))
            let way: Double = chance(place, 5) * 6 + age * 0.9
            pose.x = cos(way + i * 2) * 0.45 * part
            pose.y = sin(way * 1.3 + i * 3) * 0.5 * part
            pose.turn = sin(way + i) * 0.6 * part
            pose.opacity = 1 - 0.3 * part
        case .depart:
            // The last letter walks off and leaves the rest behind.
            guard place == count - 1, count > 1 else { break }
            let time: Double = max(age - 0.4, 0)
            pose.x = time * 0.5
            pose.y = -abs(sin(time * 6)) * 0.09
            pose.turn = sin(time * 6) * 0.09
            pose.opacity = 1 - ease((time - 1.4) / 0.9)
        case .nod:
            // Sinks to one side, then jerks awake.
            let round: Double = age.truncatingRemainder(dividingBy: 2.4)
            let after: Double = round - 1.9
            var angle: Double = 0.2 * ease(round / 1.8)
            if after > 0 { angle = 0.2 * (1 - ease(after / 0.13)) + 0.03 * exp(-after * 9) * sin(after * 50) }
            pose.turn = angle
            pose.y = (i + 0.5) * 0.55 * sin(angle)
        case .fly:
            pose.y = (-0.16 + sin(age * 2 - i * 0.55) * 0.13) * ease(age / 0.8)
            pose.turn = cos(age * 2 - i * 0.55) * 0.1 * begun
        case .sink:
            pose.y = (0.1 + sin(age * 1.4 - i * 0.5) * 0.06) * ease(age / 1.4)
            pose.turn = sin(age * 1.1 + i) * 0.05 * begun
        case .shout:
            let size: Double = 1 + 0.12 * ease(age / 0.15)
            pose.wide = size
            pose.tall = size
        case .weigh:
            // Lifted, dropped, squashed flat, and left a little low.
            let time: Double = age - i * 0.04
            if time < 0.3 {
                pose.y = -0.35 * ease(time / 0.3)
            } else if time < 0.45 {
                let part: Double = (time - 0.3) / 0.15
                pose.y = -0.35 * (1 - part * part)
            } else {
                let flat: Double = 0.32 * exp(-(time - 0.45) * 7) + 0.08
                pose.tall = 1 - flat
                pose.wide = 1 + flat * 0.4
                pose.y = flat / 2
            }
        case .flip:
            let round: Double = age.truncatingRemainder(dividingBy: 4)
            pose.turn = Double.pi * (ease((round - 0.3 - i * 0.06) / 0.5) + ease((round - 2.6 - i * 0.06) / 0.5))
        case .fade:
            let seen: Double = 0.5 + 0.5 * cos(age * 1.8 - i * 0.35)
            pose.opacity = 1 - 0.75 * (1 - seen) * begun
            pose.y = -0.06 * (1 - seen) * begun
        case .beat:
            let size: Double = 1 + 0.1 * pulse(age)
            pose.wide = size
            pose.tall = size
        case .rise:
            pose.y = (-0.16 * (i + 1) / n - 0.025 * sin(age * 2 + i * 0.6)) * ease(age / 0.8)
        case .flicker:
            pose.opacity = 1 - (0.2 + 0.2 * sin(age * 9 + i * 2.1) * sin(age * 5.3 + i)) * begun
        case .run:
            // A quick dash forwards, then a slow drift back.
            let round: Double = age.truncatingRemainder(dividingBy: 2.2)
            pose.x = 0.5 * ease(round / 0.32) * (1 - ease((round - 0.7) / 1.4))
            pose.lean = 0.25 * begun
        case .spin:
            let round: Double = age.truncatingRemainder(dividingBy: 3.4)
            pose.turn = 2 * Double.pi * ease((round - i * 0.09) / 0.9)
        case .split:
            let part: Double = ease((age - 0.25) / 0.18)
            pose.x = (i - (n - 1) / 2) * 0.05 * part
            pose.y = (chance(place, 41) - 0.5) * 0.14 * part
        case .grow:
            let size: Double = 1 + 0.13 * ease(age / 0.5)
            pose.wide = size
            pose.tall = size
        case .shrink:
            let size: Double = 1 - 0.28 * ease((age - 0.2) / 0.8)
            pose.wide = size
            pose.tall = size
        case .wave:
            pose.y = sin(age * 3.2 - i * 0.75) * 0.06 * begun
            pose.turn = cos(age * 3.2 - i * 0.75) * 0.07 * begun
        case .sleep:
            pose.y = sin(age * 1.1 - i * 0.3) * 0.035 * begun
            pose.opacity = 1 - 0.25 * (0.5 - 0.5 * cos(age * 1.1 - i * 0.3)) * begun
        case .jump:
            pose.y = -abs(sin(age * 4.5 - i * 0.45)) * 0.1 * begun
        case .leave:
            pose.x = (i - (n - 1) / 2) * 0.05 * ease(age / 1.4)
        case .slowmo:
            // The letters arrive one at a time, slowly, and the word stretches out.
            let part: Double = ease(age / 3.5)
            let gap: Double = min(0.4, 1.6 / n)
            pose.x = (i - (n - 1) / 2) * 0.12 * part
            pose.wide = 1 + 0.08 * part
            pose.opacity = ease((age + 0.5 - i * gap) / 0.8)
        case .hush:
            // Everything quiets down, and the sound comes back.
            let round: Double = age.truncatingRemainder(dividingBy: 4)
            let quiet: Double = ease((round - 0.8) / 0.7) * (1 - ease((round - 2.6) / 0.8))
            pose.opacity = 1 - 0.86 * quiet
            pose.wide = 1 - 0.04 * quiet
            pose.tall = 1 - 0.04 * quiet
        case .join:
            // The two halves of the word slide in from both sides.
            let middle: Double = (n - 1) / 2
            let side: Double = i < middle ? -1 : (i > middle ? 1 : 0)
            pose.x = side * 1.6 * (1 - slowing(age / 1.0))
            pose.opacity = ease(age / 0.4)
        }
        return pose
    }

    static func of(_ icon: WallIcon, age: Double) -> Pose {
        var pose = Pose()
        guard age > 0 else { return pose }
        let begun: Double = ease(age / 0.4)
        switch icon {
        case .sun, .snowflake: pose.turn = age * 0.7
        case .flower: pose.turn = age * 0.5
        case .disc, .wheel: pose.turn = age * 2.6
        case .star: pose.turn = sin(age * 2) * 0.2
        case .heart:
            pose.wide = 1 + 0.14 * pulse(age)
            pose.tall = pose.wide
        case .coin: pose.wide = max(abs(cos(age * 1.8)), 0.12)
        case .eye:
            let blink: Double = (age + 0.6).truncatingRemainder(dividingBy: 2.6)
            pose.tall = blink < 0.16 ? 0.12 : 1
        case .hourglass: pose.turn = Double.pi * (age / 2.6).rounded(.down) + Double.pi * ease(((age / 2.6).truncatingRemainder(dividingBy: 1) - 0.8) / 0.2)
        case .flame:
            pose.tall = 1 + 0.07 * sin(age * 9) * begun
            pose.lean = 0.07 * sin(age * 5.3) * begun
        case .bulb: pose.opacity = 1 - 0.18 * (0.5 + 0.5 * sin(age * 4)) * begun
        case .ghost: pose.y = sin(age * 2.2) * 0.07 * begun
        case .drop: pose.y = sin(age * 2.6) * 0.04 * begun
        case .moon, .globe, .smile, .clock, .note: pose.turn = sin(age * 1.7) * 0.13
        case .skull: pose.turn = sin(age * 3) * 0.09
        case .tower, .bolt, .house, .glass, .mountain: break
        }
        return pose
    }

    /// Two thumps and a rest.
    private static func pulse(_ age: Double) -> Double {
        let time: Double = age.truncatingRemainder(dividingBy: 1.05)
        let second: Double = time > 0.22 ? exp(-(time - 0.22) * 9) * 0.6 : 0
        return min(time * 14, 1) * exp(-time * 10) * 1.3 + second * min(max(time - 0.22, 0) * 14, 1)
    }
}
