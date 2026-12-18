import NaturalLanguage
import SwiftUI

/// The feeling of a part of a song. It decides the background, how words arrive and how hard the beat hits.
enum Mood: CaseIterable {
    case plain, love, happy, sad, angry, calm, dark

    /// Multiplies the beat effects.
    var force: Double {
        switch self {
        case .plain: return 1
        case .love: return 0.8
        case .happy: return 1.25
        case .sad: return 0.5
        case .angry: return 1.8
        case .calm: return 0.45
        case .dark: return 1.1
        }
    }

    /// Seconds the camera takes to reach a new line.
    var travel: Double {
        switch self {
        case .sad, .calm: return 1
        case .love: return 0.8
        case .angry: return 0.35
        default: return 0.6
        }
    }
}

enum MoodReader {
    private static func list(_ text: String) -> Set<String> { Set(text.split(whereSeparator: \.isWhitespace).map(String.init)) }

    private static let words: [(Mood, Set<String>)] = [
        (.love, list("""
        love loved lover lovers loving adore romance romantic kiss kisses kissed kissing darling sweetheart valentine heart hearts beloved
        embrace hug hugging cuddle honey sweet tender passion desire forever marry wedding beautiful gorgeous yours
        pyaar pyar ishq mohabbat dil jaan kadhal kaadhal pranayam hridayam
        """)),
        (.happy, list("""
        happy happiness joy smile smiling smiles laugh laughing laughter party dance dancing danced celebrate fun good great sunshine
        sunny summer alive free winning win winner amazing wonderful paradise cheers shine shining bright glad lucky yay hooray
        khushi santhosham santosham
        """)),
        (.sad, list("""
        sad sadness cry cried crying tear tears lonely lonesome alone miss missing missed goodbye gone lost lose losing broken hurt hurts
        hurting pain painful sorrow sorry regret empty cold fade faded fading leave leaving left rain grief mourn blue heartbreak heartache
        ache aching weep fall falling apart without never wasted dard judaai tanha virah dukham
        """)),
        (.angry, list("""
        hate hated angry anger rage mad fury furious fight fighting fought war burn burning fire scream screaming shout break breaking
        crush smash destroy kill enemy liar lies lied revenge blood hell damn blame violent riot rebel power loud bang gussa
        """)),
        (.calm, list("""
        calm peace peaceful slow slowly breathe breathing breath sleep sleeping dream dreams dreaming dreamer float floating drift drifting
        quiet silence silent soft softly gentle easy ocean sea waves river sky stars moon moonlight still rest wind breeze heaven
        lullaby clouds shanti amaidhi
        """)),
        (.dark, list("""
        dark darkness shadow shadows ghost ghosts haunted haunt haunting demon demons devil death dead die dying grave fear afraid scared
        nightmare nightmares evil monster monsters poison midnight black cursed curse creep creeping strange trapped prison chains drown
        drowning bleed bleeding
        """))
    ]
    private static let negations = list("not no never don't dont didn't won't can't cannot ain't isn't without")

    /// One mood for each line. Neighbouring lines count half, because a single word says little.
    static func read(_ lines: [[String]], english: Bool) -> [Mood?] {
        let scores = lines.map(score)
        return lines.indices.map { index in
            guard !lines[index].isEmpty else { return nil }
            var total: [Mood: Double] = scores[index]
            for near in [index - 1, index + 1] where lines.indices.contains(near) {
                for (mood, points) in scores[near] { total[mood, default: 0] += points / 2 }
            }
            // The order of allCases settles a draw the same way every time.
            var best: Mood?
            var most = 0.99
            for mood in Mood.allCases {
                let points = total[mood] ?? 0
                if points > most { most = points; best = mood }
            }
            if let best { return best }
            guard english else { return nil }
            let part = lines[max(index - 1, 0)...min(index + 1, lines.count - 1)].map { $0.joined(separator: " ") }
            let feeling = sentiment(part.joined(separator: ". "))
            return feeling < -0.7 ? .sad : (feeling > 0.8 ? .happy : nil)
        }
    }

    private static func score(_ line: [String]) -> [Mood: Double] {
        var result: [Mood: Double] = [:]
        for (index, word) in line.enumerated() {
            let isDenied = line[max(index - 3, 0)..<index].contains { negations.contains($0) }
            for (mood, known) in words where known.contains(word) {
                // "Not happy" and "don't love" are sad. Other denied words say nothing clear.
                if isDenied {
                    if mood == .happy || mood == .love { result[.sad, default: 0] += 2 }
                } else {
                    result[mood, default: 0] += 1
                }
            }
        }
        return result
    }

    /// From -1 for sad to 1 for glad, judged by the language tools in macOS.
    private static func sentiment(_ text: String) -> Double {
        guard !text.isEmpty else { return 0 }
        let tagger = NLTagger(tagSchemes: [.sentimentScore])
        tagger.string = text
        let tag = tagger.tag(at: text.startIndex, unit: .paragraph, scheme: .sentimentScore).0
        return Double(tag?.rawValue ?? "0") ?? 0
    }
}

/// Flat moving backgrounds, one for each mood.
struct MoodScenery {
    let size: CGSize
    let time: Double
    let punch: Double
    let color: Color
    let water: Turbulence

    private var width: Double { Double(size.width) }
    private var height: Double { Double(size.height) }
    private func part(_ value: Double) -> Double { value - value.rounded(.down) }

    func paint(_ mood: Mood, _ canvas: GraphicsContext) {
        switch mood {
        case .plain: break
        case .love: hearts(canvas)
        case .happy: sunburst(canvas)
        case .sad: rain(canvas)
        case .angry: shards(canvas)
        case .calm: swell(canvas)
        case .dark: eyes(canvas)
        }
    }

    private func oval(_ x: Double, _ y: Double, _ wide: Double, _ tall: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - wide, y: y - tall, width: wide * 2, height: tall * 2))
    }

    /// Hearts that rise, and swell on the beat.
    private func hearts(_ canvas: GraphicsContext) {
        for number in 0..<26 {
            let life: Double = 9 + chance(number, 1) * 9
            let age: Double = part(time / life + chance(number, 2))
            let sway: Double = sin(time * 0.8 + Double(number)) * 22
            let x: Double = chance(number, 3) * width + sway
            let y: Double = height * (1.12 - age * 1.28)
            let half: Double = (14 + chance(number, 4) * 46) * (1 + punch * 0.35)
            var heart = Path()
            heart.move(to: CGPoint(x: x, y: y + half))
            heart.addCurve(to: CGPoint(x: x, y: y - half * 0.45),
                           control1: CGPoint(x: x - half * 1.9, y: y - half * 0.1), control2: CGPoint(x: x - half * 0.9, y: y - half * 1.5))
            heart.addCurve(to: CGPoint(x: x, y: y + half),
                           control1: CGPoint(x: x + half * 0.9, y: y - half * 1.5), control2: CGPoint(x: x + half * 1.9, y: y - half * 0.1))
            canvas.fill(water.bent(heart), with: .color(color.opacity(0.3 + chance(number, 5) * 0.4)))
        }
    }

    /// Turning rays behind falling confetti.
    private func sunburst(_ canvas: GraphicsContext) {
        let middle = CGPoint(x: width / 2, y: height * 0.54)
        let reach: Double = width * 0.9
        for number in 0..<14 {
            let angle: Double = Double(number) / 14 * 2 * Double.pi + time * 0.12
            let half: Double = 0.11 + 0.05 * punch
            var ray = Path()
            ray.move(to: middle)
            ray.addLine(to: CGPoint(x: Double(middle.x) + cos(angle - half) * reach, y: Double(middle.y) + sin(angle - half) * reach))
            ray.addLine(to: CGPoint(x: Double(middle.x) + cos(angle + half) * reach, y: Double(middle.y) + sin(angle + half) * reach))
            ray.closeSubpath()
            canvas.fill(water.bent(ray), with: .color(color.opacity(0.36)))
        }
        for number in 0..<40 {
            let fall: Double = part(time / (5 + chance(number, 1) * 5) + chance(number, 2))
            var paper = canvas
            paper.translateBy(x: CGFloat(chance(number, 3) * width), y: CGFloat(fall * height * 1.1 - height * 0.05))
            paper.rotate(by: .radians(time * (1 + chance(number, 4) * 2) + Double(number)))
            paper.fill(Path(CGRect(x: -9, y: -5, width: 18, height: 10)), with: .color(color.opacity(0.75)))
        }
    }

    /// Slanted rain, with rings where it lands.
    private func rain(_ canvas: GraphicsContext) {
        for number in 0..<110 {
            let near: Double = 0.4 + chance(number, 1) * 0.6
            let fall: Double = part(time * (0.5 + near * 0.6) + chance(number, 2))
            let x: Double = chance(number, 3) * width * 1.2 - fall * height * 0.14
            let y: Double = fall * height * 1.2 - height * 0.1
            var drop = Path()
            drop.move(to: CGPoint(x: x, y: y))
            drop.addLine(to: CGPoint(x: x - 9 * near, y: y + 64 * near))
            canvas.stroke(water.bent(drop), with: .color(color.opacity(0.25 + near * 0.4)), style: StrokeStyle(lineWidth: CGFloat(1 + near * 2.4), lineCap: .round))
        }
        for number in 0..<9 {
            let turn: Double = time / 1.7 + chance(number, 7)
            let age: Double = part(turn)
            let x: Double = chance(number, Int(turn) % 997 + 11) * width
            let y: Double = height * (0.84 + chance(number, 8) * 0.13)
            canvas.stroke(water.bent(oval(x, y, 8 + age * 62, 2 + age * 13)), with: .color(color.opacity((1 - age) * 0.7)), lineWidth: 2.5)
        }
    }

    /// Fast stripes, and spikes that stab in from the edges on every kick.
    private func shards(_ canvas: GraphicsContext) {
        let step: Double = 150
        let slide: Double = part(time * 0.9) * step * 2
        var x: Double = -height + slide - step * 2
        while x < width + step {
            var stripe = Path()
            stripe.move(to: CGPoint(x: x, y: height))
            stripe.addLine(to: CGPoint(x: x + step, y: height))
            stripe.addLine(to: CGPoint(x: x + step + height * 0.8, y: 0))
            stripe.addLine(to: CGPoint(x: x + height * 0.8, y: 0))
            stripe.closeSubpath()
            canvas.fill(water.bent(stripe), with: .color(color.opacity(0.26)))
            x += step * 2
        }
        for number in 0..<18 {
            let isTop = number % 2 == 0
            let place: Double = Double(number / 2) + 0.5 + (chance(number, 1) - 0.5) * 0.7
            let base: Double = place / 9 * width
            let long: Double = height * (0.07 + chance(number, 2) * 0.1) * (1 + punch * 1.6)
            let half: Double = 26 + chance(number, 3) * 44
            let edge: Double = isTop ? 0 : height
            var spike = Path()
            spike.move(to: CGPoint(x: base - half, y: edge))
            spike.addLine(to: CGPoint(x: base + (chance(number, 4) - 0.5) * 90, y: isTop ? long : height - long))
            spike.addLine(to: CGPoint(x: base + half, y: edge))
            spike.closeSubpath()
            canvas.fill(water.bent(spike), with: .color(color.opacity(0.7)))
        }
    }

    /// Wide, slow waves stacked up the screen.
    private func swell(_ canvas: GraphicsContext) {
        for number in 0..<6 {
            let level = Double(number)
            let top: Double = height * (0.3 + level * 0.13)
            let pace: Double = time * (0.25 + level * 0.05) * (number % 2 == 0 ? 1 : -1)
            var wave = Path()
            wave.move(to: CGPoint(x: 0, y: height))
            for step in 0...40 {
                let across: Double = Double(step) / 40
                let lift: Double = sin(across * (4 + level) + pace + level) * (22 + level * 4)
                wave.addLine(to: CGPoint(x: across * width, y: top + lift))
            }
            wave.addLine(to: CGPoint(x: width, y: height))
            wave.closeSubpath()
            canvas.fill(water.bent(wave), with: .color(color.opacity(0.16)))
        }
    }

    /// Pairs of eyes that open, look around and shut again.
    private func eyes(_ canvas: GraphicsContext) {
        for number in 0..<11 {
            let turn: Double = time / (3.4 + chance(number, 1) * 3) + chance(number, 2)
            let age: Double = part(turn)
            let round = Int(turn) % 997
            let blink: Double = abs(age - 0.55) < 0.025 ? 0.1 : 1
            let open: Double = min(min(age, 1 - age) * 9, 1) * blink
            let half: Double = 13 + chance(number, 3) * 20
            let x: Double = (0.05 + 0.9 * chance(number, round + 5)) * width
            let y: Double = (0.12 + 0.8 * chance(number, round + 900)) * height
            let gaze: Double = sin(time * 1.3 + Double(number)) * half * 0.4
            for side in [-1.0, 1.0] {
                let middle: Double = x + side * half * 1.5
                canvas.fill(oval(middle, y, half, half * 0.72 * open), with: .color(color.opacity(0.85)))
                canvas.fill(oval(middle + gaze, y, half * 0.34, half * 0.5 * open), with: .color(.black.opacity(0.85)))
            }
        }
    }
}
