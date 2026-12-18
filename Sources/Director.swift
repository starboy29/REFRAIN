import Foundation

// The visual director. It reads a song once, before it plays, and decides how every line looks and moves: the typeface,
// how the words are set, where the camera goes and how letters arrive. A section keeps one idea from start to end,
// and something only changes when the song gives a reason. What the sound does live is added on top by BeatCount.

/// A typeface for the big words and one for the small words that belongs to it.
enum Voice {
    case poster, modern, press, slab, elegant

    var big: [String] {
        switch self {
        case .poster: return ["Futura-CondensedExtraBold", "Impact"]
        case .modern: return ["AvenirNext-Heavy", "Futura-Bold"]
        case .press: return ["HelveticaNeue-CondensedBlack", "Impact"]
        case .slab: return ["Rockwell-Bold", "AvenirNext-Heavy"]
        case .elegant: return ["Didot-Bold", "Baskerville-Bold"]
        }
    }
    var small: [String] {
        switch self {
        case .poster: return ["Futura-Medium", "AvenirNext-Medium"]
        case .press: return ["HelveticaNeue-Medium", "AvenirNext-Medium"]
        default: return ["AvenirNext-Medium", "Futura-Medium"]
        }
    }
}

enum Composition {
    /// Rows start at the left edge, or end at the right one.
    case left, right
    case centre
    /// Every row is stretched to the same width, like a wall of type.
    case solid
    /// The whole line in one size, calm and wide.
    case even
    /// Each row steps further to the side, up or down the stairs.
    case rising, falling
}

enum CameraMove { case down, up, across, back, swing }

/// What a line talks about, as far as a camera can show it.
enum Meaning: CaseIterable { case none, up, down, away, around, near, small }

struct Direction {
    var voice = Voice.poster
    var composition = Composition.left
    var move = CameraMove.down
    var turnsRight = false
    /// How the biggest word, the other big words and the small words arrive.
    var hero = WordEntrance.slide
    var support = WordEntrance.slide
    var small = WordEntrance.write
    /// One word may be written by hand.
    var hasScript = false
    /// Size of the words, compared with normal.
    var room: Double = 1
    /// Seconds the camera takes to get here.
    var travel: Double = 0.6
    /// How fast it creeps closer while the line is sung. Below zero it backs away.
    var drift: Double = 0.012
    /// How many kinds of word acting the line may have.
    var acts = 2
    var meaning = Meaning.none
}

/// What the director knows about a line.
struct Cue {
    /// In small letters and without punctuation.
    var words: [String]
    var text: String
    var start: Double
    var end: Double
    var mood: Mood
    var part: SongPart
    var scene: Int
    var isBreak: Bool
    /// 1 or 2 in a duet, otherwise 0.
    var singer = 0

    var length: Double { max(end - start, 0.5) }
    var wordsPerSecond: Double { Double(words.count) / min(length, 6) }
    var isSoft: Bool { mood == .sad || mood == .calm || mood == .love }

    /// From 0 for a whisper to 1 for a shout, as far as the lyrics tell.
    var drive: Double {
        var result: Double = 0.1 + 0.11 * wordsPerSecond + 0.25 * (mood.force - 1)
        if part == .chorus { result += 0.2 }
        if text.contains("!") { result += 0.1 }
        return min(max(result, 0), 1)
    }
}

enum Director {
    private static func list(_ text: String) -> Set<String> { Set(text.split(separator: " ").map(String.init)) }

    private static let meanings: [(Meaning, Set<String>)] = [
        (.up, list("rise rising higher high fly flying climb climbing above sky heaven float soar wings stars")),
        (.down, list("down fall falling fell drop dropping low lower under below sink sinking drown drowning beneath underground")),
        (.away, list("run running away road drive driving ride riding far chase chasing escape highway leaving")),
        (.around, list("around turn turning spin spinning round circle circles dizzy twist world")),
        (.near, list("close closer near hold holding touch face eyes kiss tight skin")),
        (.small, list("alone lonely small little quiet whisper silence nobody empty tiny"))
    ]

    static func meaning(_ words: [String]) -> Meaning {
        var best = Meaning.none
        var most = 0
        for (meaning, known) in meanings {
            let found = words.filter { known.contains($0) }.count
            if found > most { most = found; best = meaning }
        }
        return best
    }

    /// One typeface for the whole song, after the feeling that most of it has.
    static func voice(_ cues: [Cue]) -> Voice {
        let sung = cues.filter { !$0.isBreak }
        var best = Mood.plain
        var most = max(sung.count / 4, 1)
        for mood in Mood.allCases where mood != .plain {
            let found = sung.filter { $0.mood == mood }.count
            if found > most { most = found; best = mood }
        }
        switch best {
        case .plain, .happy: return .poster
        case .love, .sad, .calm: return .modern
        case .angry: return .press
        case .dark: return .slab
        }
    }

    static func plan(_ cues: [Cue]) -> [Direction] {
        let song = voice(cues)
        var result: [Direction] = []
        var scene = -1
        var line = 0                  // how many lines the section has had
        var sinceSwing = 10
        var right = false
        var lastMeaning = Meaning.none
        for cue in cues {
            var now = Direction()
            now.voice = song
            if cue.isBreak {
                result.append(now)
                continue
            }
            let opens = cue.scene != scene
            line = opens ? 0 : line + 1
            scene = cue.scene
            sinceSwing += 1

            let said = meaning(cue.words)
            now.meaning = said == lastMeaning ? .none : said        // the same idea twice in a row is a tic
            lastMeaning = now.meaning
            now.voice = typeface(cue, song)
            now.composition = composition(cue, now.meaning)
            (now.hero, now.support, now.small) = entrances(cue)
            now.hasScript = cue.part != .chorus && (cue.isSoft || cue.mood == .plain) && cue.words.count >= 4

            let maySwing = sinceSwing >= 4 && !cue.isSoft
            if maySwing, now.meaning == .around || (opens && cue.drive > 0.4) {
                now.move = .swing
                right.toggle()
                now.turnsRight = right
                sinceSwing = 0
            } else if now.meaning == .up {
                now.move = .up
            } else if now.meaning == .down {
                now.move = .down
            } else if now.meaning == .away {
                now.move = .across
            } else if cue.part == .chorus {
                now.move = line % 2 == 0 ? .down : .across
            } else {
                now.move = cue.scene % 2 == 0 ? .down : .across
            }

            now.travel = cue.mood.travel * cue.part.travel * (1.15 - 0.35 * cue.drive)
            now.drift = cue.mood == .sad || cue.mood == .dark ? -0.01 : 0.008 + 0.008 * cue.drive
            if now.meaning == .near { now.room = 1.07; now.drift = 0.022 }
            if now.meaning == .small { now.room = 0.72; now.drift = -0.018 }
            now.acts = cue.wordsPerSecond > 3.6 ? 1 : 2              // fast lines are hard enough to read
            result.append(now)
        }
        return result
    }

    private static func typeface(_ cue: Cue, _ song: Voice) -> Voice {
        if cue.mood == .angry { return .press }
        if cue.part == .chorus { return song }
        return cue.mood == .love || cue.mood == .sad ? .elegant : song
    }

    private static func composition(_ cue: Cue, _ meaning: Meaning) -> Composition {
        let fits = cue.words.count >= 2 && cue.words.count <= 7
        if fits, meaning == .up { return .rising }
        if fits, meaning == .down { return .falling }
        if cue.singer == 1 { return .left }
        if cue.singer == 2 { return .right }
        if cue.part == .chorus { return .solid }
        if cue.isSoft { return cue.words.count >= 4 ? .even : .centre }
        return .left
    }

    /// One pair for a whole section. Every chorus of a song gets the same one.
    private static func entrances(_ cue: Cue) -> (WordEntrance, WordEntrance, WordEntrance) {
        if cue.part == .chorus {
            switch cue.mood {
            case .sad, .calm: return (.track, .slide, .slide)
            case .love: return (.pop, .slide, .slide)
            case .angry: return (.slam, .skew, .slide)
            default: return (.slam, .slide, .slide)
            }
        }
        switch cue.mood {
        case .love: return (.track, .pop, .write)
        case .happy: return (.pop, .slide, .slide)
        case .sad: return (.track, .track, .write)
        case .calm: return (.track, .slide, .write)
        case .angry: return (.skew, .stretch, .slide)
        case .dark: return (.stretch, .track, .write)
        case .plain:
            let pairs: [(WordEntrance, WordEntrance, WordEntrance)] = [(.slide, .slide, .write), (.stretch, .slide, .write),
                                                                       (.pop, .slide, .slide), (.skew, .slide, .write)]
            return pairs[cue.scene % pairs.count]
        }
    }

    // MARK: Airy scenes

    /// Posters are loud: bars, blocks and hard cuts. They suit songs with drive, and the dark ones. Tender, sad and calm songs never get them.
    static func fitsPoster(_ cues: [Cue], _ index: Int) -> Bool {
        let cue = cues[index]
        if cue.isSoft || voice(cues) == .modern { return false }          // the second one means that most of the song is soft
        if cue.mood == .dark { return true }
        let section = cues.filter { $0.scene == cue.scene && !$0.isBreak }
        let drive: Double = section.reduce(0) { $0 + $1.drive } / Double(max(section.count, 1))
        return drive >= 0.25 && !section.contains { $0.isSoft }
    }

    private static let outside = list("sun sky day night moon home horizon sunset sunrise morning sea ocean road city stand alone shadow light")
    private static let heard = list("hear sound voice call calling phone music song sing radio listen say said talk tell scream noise beat")
    private static let torn = list("two both between half other never but without apart against change wrong right lie true black white different")
    private static let flowing = list("dance dancing river wave waves water around crazy move moving dream high fly flying swing rhythm drunk snake")
    private static let inward = list("into inside deep deeper through dream see look eyes mind head fall falling again forever time lost closer")
    private static let told = list("you your promise letter name write love heart mine yours remember secret")

    /// The scene that suits a line best. The ones that were just shown have to be much better to come back.
    static func scene(_ cue: Cue, isRepeated: Bool, isPoster: Bool, recent: [AiryScene]) -> AiryScene {
        let count = cue.words.count
        let perWord: Double = cue.length * 0.66 / Double(max(count, 1))
        func says(_ known: Set<String>) -> Double { cue.words.contains { known.contains($0) } ? 1 : 0 }
        var best = isPoster ? AiryScene.bars : AiryScene.quote
        var most = -Double.infinity
        for scene in AiryScene.allCases where scene.isPoster == isPoster {
            var score: Double = 0
            switch scene {
            case .signal:
                if count < 3 || count > 10 { continue }
                score = 1 + 1.6 * says(heard)
            case .card:
                if count > 11 { continue }
                score = 1 + 1.2 * says(told)
            case .tiles:
                if count < 2 || count > 5 { continue }
                score = 0.5 + (isRepeated ? 2 : 0) + cue.drive
            case .ball:
                if perWord < 0.24 || count < 3 || count > 9 { continue }
                score = 0.8 + (cue.mood == .happy ? 1.2 : 0) - (cue.isSoft ? 1 : 0)
            case .horizon:
                if count > 6 { continue }
                score = 0.9 + 1.6 * says(outside)
            case .quote:
                score = 0.9 + (cue.isSoft ? 1 : 0) + (count > 8 ? 1 : 0)
            case .bars:
                if count < 2 || count > 12 { continue }
                score = 1.1 + 0.8 * cue.drive - (cue.mood == .dark ? 0.4 : 0)
            case .bricks:
                if count > 4 || cue.mood == .dark { continue }
                score = 0.5 + (cue.mood == .happy ? 0.5 : 0) + (isRepeated ? 2 : 0) + cue.drive
            case .split:
                if count > 6 { continue }
                score = 1 + 1.4 * says(torn) + (cue.mood == .dark ? 0.6 : 0)
            case .snake:
                if count > 7 || cue.mood == .dark { continue }
                score = 0.8 + 1.4 * says(flowing) + (cue.mood == .happy ? 0.9 : 0)
            case .giant:
                if count > 3 || perWord < 0.3 { continue }
                score = 1.5
            case .badge:
                score = 0.95 + (cue.mood == .dark ? 0.8 : 0) - (cue.mood == .happy ? 0.5 : 0) + (count > 8 ? 1 : 0)
            case .frames:
                if count > 9 { continue }
                score = 1 + 1.5 * says(inward)
            case .film:
                if count > 10 { continue }
                score = 0.6 + (cue.isSoft ? 1.5 : 0) + (cue.mood == .sad ? 0.8 : 0) + 0.4 * says(told) - 1.2 * cue.drive
            case .paper:
                if count > 9 { continue }
                score = 0.9 + (cue.mood == .happy ? 0.6 : 0) + 0.5 * says(torn) + (isRepeated ? 0.4 : 0)
            case .tv:
                if count > 8 { continue }
                score = 0.8 + (cue.mood == .dark ? 1.0 : 0) + 1.1 * says(heard)
            }
            if recent.last == scene { score -= 10 }
            if recent.dropLast().last == scene { score -= 1.2 }
            if score > most { most = score; best = scene }
        }
        return best
    }
}

/// When each word of a line is sung. Lyric files usually only say when a line starts, so the rest is worked out from the words:
/// long ones take longer, small ones hurry by, and a comma is a breath.
enum WordTiming {
    /// - Parameter stamps: the real times, for the few lyric files that have them
    /// - Returns: seconds after the start of the line, one for each word
    static func times(_ words: [String], start: Double, end: Double, isSlow: Bool, stamps: [Double]) -> [Double] {
        guard !words.isEmpty else { return [0] }
        if stamps.count == words.count {
            var last: Double = 0
            return stamps.map { stamp in
                last = max(stamp - start, last)
                return last
            }
        }
        let weights: [Double] = words.map(weight)
        let total: Double = weights.reduce(0, +)
        let most: Double = isSlow ? 0.46 : 0.36
        let span: Double = min(max(end - start, 0.5) * 0.66, Double(words.count) * most)
        var passed: Double = 0
        return weights.map { weight in
            let time: Double = span * passed / total
            passed += weight
            return time
        }
    }

    private static func weight(_ word: String) -> Double {
        let vowels: Set<Character> = ["a", "e", "i", "o", "u", "y", "é", "è", "á", "à", "í", "ó", "ú", "ü", "ö", "ä"]
        let letters = Array(word.lowercased())
        var parts = 0
        var wasVowel = false
        for letter in letters {
            let isVowel = vowels.contains(letter)
            if isVowel, !wasVowel { parts += 1 }
            wasVowel = isVowel
        }
        let plain = String(letters.filter { $0.isLetter || $0.isNumber })
        if plain.hasSuffix("e"), parts > 1, !plain.hasSuffix("le") { parts -= 1 }          // "love" is one syllable
        if parts == 0 { parts = max(letters.count / 3, 1) }                                // other scripts
        var result: Double = 0.45 + 0.55 * Double(parts)
        if WallBuilder.quietWords.contains(plain) { result *= 0.7 }
        if let last = letters.last, ",.;:!?-–—".contains(last) { result += 0.5 }
        return result
    }
}

/// Keeps the colours of a look, because working them out from the cover on every frame is a waste.
final class Palette {
    private struct Key: Hashable {
        var scene: Int
        var mood: Mood
        var part: SongPart
        var step: Int
    }
    /// The words trade colours when this changes, and the background takes another one.
    private var step = 0
    private var cover: [Ink] = []
    private var known: [Key: WallColors] = [:]

    func turned(_ swaps: Int) -> Palette {
        step = swaps % 3
        return self
    }

    func colors(_ cover: [Ink], _ scene: Int, _ mood: Mood, _ part: SongPart) -> WallColors {
        if cover != self.cover {
            self.cover = cover
            known = [:]
        }
        let isPeak = scene >= Moments.peakScene
        let key = Key(scene: scene % 6 + (isPeak ? 6 : 0), mood: mood, part: part, step: isPeak ? 0 : step)
        if let found = known[key] { return found }
        var made = WallColors(cover: cover, scene: isPeak ? scene - Moments.peakScene : scene, mood: mood, part: part,
                              step: isPeak ? 0 : step)
        if isPeak { made = WallColors(turned: made) } else if step > 0 { made = WallColors(swapped: made, step) }
        known[key] = made
        return made
    }
}
