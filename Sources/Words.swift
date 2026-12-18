import AppKit
import CoreText
import SwiftUI

// Kinetic typography. Each lyric line becomes a block of big and small words, the blocks sit side by side
// on one endless flat wall, and the camera swings to each block as its line is sung.

// MARK: What is on the wall

/// One letter as an outline, so that it can be drawn, stretched and popped on its own.
struct WallLetter {
    var path: Path
    var x: Double
    var width: Double
    /// Which word of its row it belongs to, and its place in that word.
    var word = 0
    var place = 0
    /// Its edges as points, only for lines next to a part without singing.
    var rings: [[CGPoint]] = []
    /// Set when the word shows what it means.
    var mark: LetterMark?
}

enum WordInk { case light, middle, soft, accent, mixed }
enum WordEntrance { case write, pop, slide, stretch, skew, track, slam }

struct WallRow {
    var letters: [WallLetter] = []
    var x: Double = 0
    var y: Double = 0            // baseline
    var width: Double = 0
    var height: Double = 0
    var scale: Double = 1
    var firstWord = 0
    var isHero = false
    var ink = WordInk.light
    var entrance = WordEntrance.pop
    /// All letters as one outline, for when they stand still. Nil if letters have colours or a life of their own.
    var whole: Path?
    /// The biggest row without a life of its own. In choruses it shows the cover.
    var isWindow = false
    /// The name of its typeface.
    var face = ""
}

struct WallBlock {
    var rows: [WallRow]
    var words: Int
    var start: Double
    var width: Double
    var height: Double
    var x: Double = 0
    var y: Double = 0
    var angle: Double = 0
    var scene = 0
    /// A part without singing, where shapes dance.
    var isBreak = false
    var mood = Mood.plain
    var part = SongPart.plain
    /// The first line of a chorus.
    var opensChorus = false
    /// Set when the line is shown in the airy look instead of on the wall.
    var airy: AiryLine?
    /// The pale look of a poster line, in case the music turns out to be too quiet for a poster.
    var calm: AiryLine?
    var direction = Direction()
    /// When each word is sung, in seconds after the start.
    var times: [Double] = [0]
    /// How long the last word probably lasts.
    var hold: Double = 0
    /// The one big moment of the song.
    var isPeak = false
    /// How many lines of earlier choruses are on the wall behind it.
    var recalls = 0
    var carry: Carry?
    var singer = 0

    func time(of word: Int) -> Double { times.isEmpty ? 0 : times[min(max(word, 0), times.count - 1)] }
}

/// Where the beat is: how many hits so far, and how long ago the last one was.
struct BeatCount {
    var count = 0
    var since: Double = 10
    /// Seconds since the last real kick, and how hard it was.
    var kick: Double = 10
    var power: Double = 0
    /// Grows from 0 to 1 while the drums are missing.
    var tension: Double = 0
    /// Full just after the drums come back.
    var blast: Double = 0
    var sinceDrop: Double = 100
    var dropPower: Double = 0
    var drops = 0
    /// The clock of the background.
    var flow: Double = 0
    /// How much is going on in the music, from 0 to 1. Changes slowly.
    var energy: Double = 0.5
    /// Full while the music is cut off completely.
    var silence: Double = 0
    /// How often the words have swapped colours on a drum hit.
    var swaps = 0

    /// How strong the effects are, from 0 to 1.
    static let strength: Double = 0.5
    /// Full at the moment of the kick and gone a moment later. The stillness in between is what makes it feel hard.
    var punch: Double { kick < 1 ? power * exp(-kick * 7.5) : 0 }
}

/// Turns lyrics into blocks and gives each one a place. Done once per song.
@MainActor
final class WordWall {
    private(set) var blocks: [WallBlock] = []
    private(set) var echoes: [WallEcho] = []
    private(set) var title: [TitleRow] = []
    let palette = Palette()
    let film = CoverFilm()
    /// Every chorus line in the order it is sung.
    private(set) var memory: [TitleRow] = []
    /// The title and the artist, for the end.
    private(set) var credits: [TitleRow] = []
    private var key = ""
    private var shown: Double = 0

    func prepare(_ track: Track?, _ lyrics: [LyricLine]) {
        let wanted = "\(track?.key ?? "")#\(lyrics.count)"
        guard wanted != key else { return }
        key = wanted
        shown = 0
        quietScenes = []
        lastLooked = -1
        usual = 0.5
        watch.forget()
        let voices = EchoReader.split(DuetReader.read(lyrics))
        let script = track.map { WallBuilder.script(for: $0, voices.lines) } ?? []
        blocks = WallBuilder.build(script)
        memory = WallBuilder.remember(script, &blocks)
        echoes = WallBuilder.echoes(voices.echoes)
        title = track.map { WallBuilder.title(TitleSplitter.name(title: $0.title, artist: $0.artist), blocks.first?.direction.voice ?? .poster) } ?? []
        credits = track.map { WallBuilder.credits(TitleSplitter.name(title: $0.title, artist: $0.artist), $0.artist, blocks.first?.direction.voice ?? .poster) } ?? []
    }

    /// Sections that were found to be quiet, and the last line that was looked at.
    private var quietScenes: Set<Int> = []
    private var lastLooked = -1
    private var hears = false
    /// How much usually goes on in this song. Changes very slowly.
    private var usual: Double = 0.5

    /// The music has the last word: when a section is quiet, or much quieter than the rest of the song, its posters turn into pale scenes.
    /// It looks again at every line, because right after a loud chorus nobody can tell yet. A line on the screen never changes.
    func settle(at time: Double) {
        guard hears, let now = blocks.lastIndex(where: { $0.start <= time + 0.35 }), now != lastLooked else { return }
        lastLooked = now
        let scene = blocks[now].scene
        guard blocks[now].calm != nil, !quietScenes.contains(scene) else { return }
        guard energy < 0.5 || energy < usual - 0.15 else { return }
        quietScenes.insert(scene)
        for index in blocks.indices where blocks[index].scene == scene && blocks[index].start > time {
            if let calm = blocks[index].calm { blocks[index].airy = calm }
        }
    }

    /// Set while the Mac is really locked. A preview has no password to show.
    var isLocked = false
    private var pointer = CGPoint.zero
    private var pointerMoved = Date.distantPast

    /// True for a few seconds after a key press, a click or a pointer move on the lock screen.
    func wantsPassword(at date: Date) -> Bool {
        guard isLocked else { return false }
        let here = NSEvent.mouseLocation
        if here != pointer {
            pointer = here
            pointerMoved = date
        }
        let touched = [CGEventType.keyDown, .mouseMoved, .leftMouseDown].contains {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) < 8
        }
        return touched || date.timeIntervalSince(pointerMoved) < 8
    }

    private var watch = DropWatch()
    private var power: Double = 0
    private var count = 0
    private var lastHit = Date.distantPast
    private var lastKick = Date.distantPast
    private var lastHeard: Date?
    private var heardHits: Int?
    /// When the last drum hits were, to tell a beat from a stray sound.
    private var recent: [Date] = []
    private var energy: Double = 0.5
    private var silence: Double = 0
    private var quietFor: Double = 0
    private var swaps = 0
    private var lastSwap = Date.distantPast

    /// Follows the drums. The sound meter finds the hits, and ignores voices.
    func listen(_ beat: Beat, at date: Date) -> BeatCount {
        let passed = min(max(date.timeIntervalSince(lastHeard ?? date), 0), 0.2)
        if lastHeard == nil || passed >= 0.004 {                 // a second display asks for the same moment
            lastHeard = date
            let isKick = beat.hits != nil && heardHits != nil && beat.hits != heardHits
            heardHits = beat.hits
            hears = beat.hits != nil
            watch.step(passed * (1 - 0.95 * silence), isKick: isKick)
            if isKick {
                recent = recent.filter { date.timeIntervalSince($0) < 4 } + [date]
                // A lone thump hardly moves anything. Five hits in four seconds are a beat.
                let groove: Double = min(Double(recent.count) / 5, 1)
                power = beat.hitPower * groove
                lastKick = date
                // Only a real beat swaps colours, and never more than twice a second, so that it doesn't flicker.
                if groove >= 0.6, date.timeIntervalSince(lastSwap) > 0.5 {
                    swaps = (swaps + 1) % 3000
                    lastSwap = date
                }
                count = (count + 1) % 100_000
                lastHit = date
            } else if date.timeIntervalSince(lastHit) > 2.4 {
                count = (count + 1) % 100_000   // without drums the shapes still move on, slowly
                lastHit = date
            }
            let hits = recent.filter { date.timeIntervalSince($0) < 4 }.count
            let loud: Double = beat.bands.reduce(0, +) / Double(max(beat.bands.count, 1))
            let wanted: Double = 0.55 * min(Double(hits) / 7, 1) + 0.45 * min(loud * 1.8, 1)
            energy += (wanted - energy) * (1 - exp(-passed / 1.8))
            usual += (energy - usual) * (1 - exp(-passed / 25))
            // Only a real cut counts, not a soft part. Without the sound itself nothing can be known.
            quietFor = beat.hits != nil && loud < 0.03 ? quietFor + passed : 0
            let isCut = quietFor > 0.3 && quietFor < 6
            silence += ((isCut ? 1 : 0) - silence) * (1 - exp(-passed / (isCut ? 0.16 : 0.06)))
        }
        return BeatCount(count: count, since: date.timeIntervalSince(lastHit), kick: date.timeIntervalSince(lastKick), power: power,
                         tension: watch.tension, blast: watch.blast, sinceDrop: watch.sinceDrop, dropPower: watch.dropPower,
                         drops: watch.drops, flow: watch.flow, energy: energy, silence: silence, swaps: swaps)
    }

    /// The player is asked for its position every few seconds. This hides the tiny steps back that causes.
    func steady(_ time: Double) -> Double {
        if time < shown, shown - time < 0.4 { return shown }
        shown = time
        return time
    }
}

enum WallBuilder {
    static let quietWords: Set<String> = Set("""
    a an the and or but of to in on at by for from with as is am are was were be been it its it's i i'm i'll i've i'd me my you your \
    you're we we're our us he she they them his her this that these those so if then than do does did not no don't can't will would \
    can could just when what who how all up out into oh ooh yeah la na uh hey got get there where
    """.split(separator: " ").map(String.init))

    /// The lines to show. An empty text stands for a part without singing.
    static func script(for track: Track, _ lyrics: [LyricLine]) -> [LyricLine] {
        func isEmpty(_ line: LyricLine) -> Bool { line.text.trimmingCharacters(in: .whitespaces).isEmpty }
        var lines: [LyricLine] = []
        func pause(_ time: Double) -> LyricLine { LyricLine(id: 0, time: time, text: "") }
        let sung = lyrics.filter { !isEmpty($0) }
        guard let first = sung.first else {
            return [LyricLine(id: 0, time: 0, text: "")]      // no synced lyrics, so shapes dance all the way
        }
        if first.time > 1.5 { lines.append(pause(0)) }
        for (index, line) in sung.enumerated() {
            lines.append(line)
            let next = index + 1 < sung.count ? sung[index + 1].time : max(track.duration, line.time)
            // Good lyric files mark where the singing stops with an empty line. Otherwise guess from the length.
            let marked = lyrics.first { isEmpty($0) && $0.time > line.time + 0.5 && $0.time < next }?.time
            let words = line.text.split(separator: " ").count
            let stops = marked ?? line.time + max(3, Double(words) * 0.5 + 1.5)
            if next - stops > 5 { lines.append(pause(stops)) }
        }
        return lines.enumerated().map { index, line in
            var line = line
            line.id = index
            return line
        }
    }

    static func build(_ lines: [LyricLine]) -> [WallBlock] {
        let english = Pictures.isMostlyEnglish(lines.map(\.text).joined(separator: "\n"))
        let plainWords: [[String]] = lines.map { $0.text.split(whereSeparator: { $0.isWhitespace }).map { bare(String($0)) } }
        let moods = MoodReader.read(plainWords, english: english)
        let parts = ChorusFinder.parts(plainWords.map { $0.filter { !$0.isEmpty } })
        // A feeling lasts until another one comes, or for four lines that say nothing.
        var mood = Mood.plain
        var silent = 0
        let steady: [Mood] = moods.map { found in
            if let found { mood = found; silent = 0 } else { silent += 1 }
            if silent > 4 { mood = .plain }
            return mood
        }
        // Which lines belong together. First the sections, then the director, then the words.
        var scenes = [Int](repeating: 0, count: lines.count)
        var feelings = steady
        var opens = [Bool](repeating: false, count: lines.count)
        var scene = parts.first == .chorus ? 2 : 0
        if !scenes.isEmpty { scenes[0] = scene }
        var since = 0
        for index in lines.indices.dropFirst() {
            since += 1
            let gap: Double = lines[index].time - lines[index - 1].time
            let feelsNew = steady[index] != feelings[index - 1] && since >= 2
            let isChorus = parts[index] == .chorus
            let turns = isChorus != (parts[index - 1] == .chorus)
            // A chorus keeps one look from start to end, and it is the same look every time it comes back.
            if turns || (!isChorus && (since >= 6 || (since >= 3 && gap > 4.5) || feelsNew)) {
                scene += 1
                if isChorus {
                    while scene % 6 != 2 { scene += 1 }
                    opens[index] = !lines[index].text.isEmpty
                } else if scene % 6 == 2 {
                    scene += 1
                }
                since = 0
            } else {
                feelings[index] = feelings[index - 1]
            }
            scenes[index] = scene
        }
        let cues: [Cue] = lines.indices.map { index in
            let end: Double = index + 1 < lines.count ? lines[index + 1].time : lines[index].time + 5
            return Cue(words: plainWords[index].filter { !$0.isEmpty }, text: lines[index].text, start: lines[index].time, end: end,
                       mood: feelings[index], part: parts[index], scene: scenes[index], isBreak: lines[index].text.isEmpty, singer: lines[index].singer)
        }
        let plan = Director.plan(cues)

        var blocks: [WallBlock] = []
        for index in lines.indices {
            var made = block(lines[index], index, english, cues[index], plan[index])
            made.mood = feelings[index]
            made.part = parts[index]
            made.scene = scenes[index]
            made.opensChorus = opens[index]
            made.direction = plan[index]
            made.singer = cues[index].singer
            if !made.isBreak {
                let raw = lines[index].text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
                made.times = WordTiming.times(raw, start: cues[index].start, end: cues[index].end,
                                              isSlow: made.mood == .sad || made.mood == .calm, stamps: lines[index].stamps)
                // A long last row would grow off the screen.
                let last = made.rows.last.map { raw.count - $0.firstWord } ?? 3
                if last <= 2 { made.hold = min(cues[index].end - cues[index].start - (made.times.last ?? 0), 6) }
            }
            if let last = blocks.last {
                let earlier = blocks.dropLast().suffix(2).filter { !$0.isBreak }
                place(&made, after: last, clearOf: Array(earlier))
            }
            blocks.append(made)
        }

        // Choruses get the wall. In between, the looks take turns, starting with the airy one.
        var lastScene = -1
        var turns = 0
        var style = SongStyle.wall
        var recent: [AiryScene] = []
        var recentCalm: [AiryScene] = []
        let posters = cues.indices.filter { !cues[$0].isBreak && Director.fitsPoster(cues, $0) }
        let mayPoster = Set(posters.map { scenes[$0] })
        for index in blocks.indices where !blocks[index].isBreak {
            if blocks[index].scene != lastScene {
                lastScene = blocks[index].scene
                if blocks[index].part == .chorus || blocks[index].mood == .angry || blocks[index].singer != 0 {
                    style = .wall
                } else {
                    // Every other section is for the wall. In between, the feeling decides: posters need energy or darkness.
                    style = turns % 2 == 1 ? .wall : (mayPoster.contains(scenes[index]) ? .poster : .airy)
                    turns += 1
                }
            }
            // The first line after a break comes out of the dancing shapes, which only the wall can do.
            guard style != .wall, blocks[index].singer == 0, index == 0 || !blocks[index - 1].isBreak else { continue }
            let isRepeated = index > 0 && cues[index - 1].words == cues[index].words
            let scene = Director.scene(cues[index], isRepeated: isRepeated, isPoster: style == .poster, recent: recent)
            recent.append(scene)
            blocks[index].airy = airy(lines[index], english, scene, acts: plan[index].acts)
            // The words alone can't tell how loud a song is, so the pale look waits next to it. Dark songs stay dark.
            if style == .poster, cues[index].mood != .dark {
                let other = Director.scene(cues[index], isRepeated: isRepeated, isPoster: false, recent: recentCalm)
                recentCalm.append(other)
                blocks[index].calm = airy(lines[index], english, other, acts: plan[index].acts)
            }
        }
        // A lively song gets a breath: its gentlest verse is pale from the start, if there are enough others.
        if let gentle = Moments.gentlest(blocks, cues.map(\.drive)) {
            for index in blocks.indices where blocks[index].scene == gentle {
                if let calm = blocks[index].calm { blocks[index].airy = calm }
            }
        }
        if let peak = Moments.peak(blocks, cues.map(\.drive)) {
            blocks[peak].isPeak = true
            blocks[peak].scene += Moments.peakScene
            blocks[peak].direction.room = max(blocks[peak].direction.room, 1.1)
            for row in blocks[peak].rows.indices where blocks[peak].rows[row].entrance != .write { blocks[peak].rows[row].entrance = .slam }
        }
        for index in blocks.indices.dropFirst() {
            let old = blocks[index - 1]
            let new = blocks[index]
            guard !old.isBreak, !new.isBreak, old.airy == nil, new.airy == nil else { continue }
            let oldWords = lines[index - 1].text.split(whereSeparator: { $0.isWhitespace }).map { bare(String($0)) }
            let newWords = lines[index].text.split(whereSeparator: { $0.isWhitespace }).map { bare(String($0)) }
            blocks[index].carry = Carry.find(old, oldWords, new, newWords)
        }
        // The lines on both sides of a break turn into shapes or come out of them.
        for index in blocks.indices where !blocks[index].isBreak && blocks[index].airy == nil {
            let comesFrom = index > 0 && blocks[index - 1].isBreak
            let turnsInto = index + 1 < blocks.count && blocks[index + 1].isBreak
            guard comesFrom || turnsInto else { continue }
            for row in blocks[index].rows.indices {
                for letter in blocks[index].rows[row].letters.indices {
                    blocks[index].rows[row].letters[letter].rings = Outline.rings(of: blocks[index].rows[row].letters[letter].path)
                }
            }
        }
        return blocks
    }

    /// Puts a block where the camera should go next. If that would land on an older line, it takes another way.
    private static func place(_ block: inout WallBlock, after last: WallBlock, clearOf earlier: [WallBlock]) {
        if block.isBreak {                       // nothing to look at there, so the camera stays put
            block.x = last.x
            block.y = last.y
            block.angle = last.angle
            block.width = last.width
            block.height = last.height
            return
        }
        let ways: [CameraMove] = [block.direction.move, .across, .down, .back, .up]
        for way in ways {
            let spot = moved(block, way, after: last)
            let box = area(spot)
            if !earlier.contains(where: { area($0).intersects(box) }) {
                block = spot
                block.direction.move = way
                return
            }
        }
        block = moved(block, block.direction.move, after: last)
    }

    private static func moved(_ block: WallBlock, _ way: CameraMove, after last: WallBlock) -> WallBlock {
        var block = block
        let gap: Double = 90
        var across: Double = 0
        var down: Double = 0
        var turn: Double = 0
        switch way {
        case .down: down = last.height / 2 + gap + block.height / 2
        case .up: down = -(last.height / 2 + gap + block.height / 2)
        case .across: across = last.width / 2 + gap + block.width / 2
        case .back: across = -(last.width / 2 + gap + block.width / 2)
        case .swing:
            if block.direction.turnsRight {
                turn = Double.pi / 2
                across = (block.height - last.width) * 0.3
                down = last.height / 2 + gap + block.width / 2
            } else {
                turn = -Double.pi / 2
                across = last.width / 2 + gap + block.height / 2
                down = (last.height - block.width) * 0.3
            }
        }
        let c = cos(last.angle)
        let s = sin(last.angle)
        block.x = last.x + across * c - down * s
        block.y = last.y + across * s + down * c
        block.angle = last.angle + turn
        return block
    }

    /// The part of the wall a block covers. Blocks only ever stand in quarter turns.
    private static func area(_ block: WallBlock) -> CGRect {
        let lies = abs(sin(block.angle)) > 0.5
        let wide: Double = lies ? block.height : block.width
        let tall: Double = lies ? block.width : block.height
        return CGRect(x: block.x - wide / 2, y: block.y - tall / 2, width: wide, height: tall)
    }

    /// The words of a line for the airy look.
    private static func airy(_ line: LyricLine, _ english: Bool, _ scene: AiryScene, acts: Int) -> AiryLine {
        let words = line.text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let face: NSFont
        switch scene {
        case .quote: face = font(["Didot-Bold", "Baskerville-SemiBold", "Georgia-Bold"], .medium)
        case .horizon, .ball: face = font(["Futura-Bold", "AvenirNext-Heavy"], .heavy)
        case .bars, .bricks, .split, .snake, .giant, .badge, .frames: face = font(["AvenirNext-Heavy", "Futura-Bold"], .black)
        case .film: face = font(["HelveticaNeue-Medium", "AvenirNext-Medium"], .medium)
        case .paper: face = font(["Futura-CondensedExtraBold", "AvenirNextCondensed-Heavy", "AvenirNext-Heavy"], .black)
        case .tv: face = font(["HelveticaNeue-Bold", "AvenirNext-Bold"], .bold)
        default: face = font(["AvenirNext-Bold", "Futura-Bold"], .bold)
        }
        let marks = Pictures.find(words.map(bare), english: english, most: acts)
        let shapes: [AiryWord] = words.enumerated().map { number, word in
            let keepsCase: Bool = scene == .quote || scene == .film
            let text = keepsCase && marks[number]?.icon == nil ? word : word.uppercased()
            let shape = outline(text, face, spacing: 0, letterMarks(text, [marks[number]]))
            return AiryWord(letters: shape.letters, width: shape.width)
        }
        return AiryLine(scene: scene, words: shapes, height: Double(face.capHeight))
    }

    /// Background vocals stay until the next ones, or for a few seconds.
    static func echoes(_ lines: [LyricLine]) -> [WallEcho] {
        let face = font(["Futura-CondensedExtraBold", "AvenirNext-Heavy"], .black)
        return lines.enumerated().map { index, line in
            let words = line.text.split(separator: " ").count
            var end: Double = line.time + min(max(2.4, Double(words) * 0.45 + 1.6), 6)
            if index + 1 < lines.count { end = max(min(end, lines[index + 1].time - 0.25), line.time + 0.3) }
            var height: Double = 1
            var parts: [WallEcho.Part] = []
            for piece in EchoReader.pieces(line.text.uppercased()) {
                let shape = outline(piece, face, spacing: 0)
                var path = Path()
                for letter in shape.letters {
                    path.addPath(letter.path, transform: CGAffineTransform(translationX: CGFloat(letter.x), y: 0))
                }
                height = max(height, shape.height)
                parts.append(WallEcho.Part(path: path, width: shape.width))
            }
            return WallEcho(parts: parts, height: height, start: line.time, end: end)
        }
    }

    // MARK: One line

    private struct Draft {
        var words: [String]
        var big: Bool
        var hero = false
        var text: String { words.joined(separator: " ") }
    }

    private static func bare(_ word: String) -> String {
        word.lowercased().trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
    }

    private static func drafts(_ words: [String], _ marks: [Int: WordMark]) -> [Draft] {
        var result: [Draft] = []
        var small: [String] = []
        for (index, word) in words.enumerated() {
            let plain = bare(word)
            if marks[index] == nil, quietWords.contains(plain) || plain.count <= 2 {
                small.append(word)
                if small.count == 4 { result.append(Draft(words: small, big: false)); small = [] }
            } else {
                // A single small word would look lost on its own row, so it goes with the big one after it.
                let lead: [String] = small.count == 1 ? small : []
                if small.count > 1 { result.append(Draft(words: small, big: false)) }
                small = []
                // "no" and "not" share a row with the word they deny, if it is a strong one.
                let follows: Bool = index > 0 && marks[index - 1]?.act == .strike
                if follows, let before = result.last, before.big, before.words.count == 1 {
                    result[result.count - 1] = Draft(words: before.words + [word], big: true)
                } else {
                    result.append(Draft(words: lead + [word], big: true))
                }
            }
        }
        if small.count == 1, let last = result.last, last.big {
            result[result.count - 1] = Draft(words: last.words + small, big: true)
        } else if !small.isEmpty {
            result.append(Draft(words: small, big: false))
        }
        if !result.contains(where: { $0.big }) {
            result = stride(from: 0, to: words.count, by: 2).map {
                Draft(words: Array(words[$0..<min($0 + 2, words.count)]), big: true)
            }
        }
        while result.count > 4 {                 // join the two neighbours that make the shortest row
            var best = 0
            var bestLength = Int.max
            for index in 0..<(result.count - 1) {
                let mixed = result[index].big != result[index + 1].big ? 6 : 0
                let length = result[index].text.count + result[index + 1].text.count + mixed
                if length < bestLength { bestLength = length; best = index }
            }
            let joined = Draft(words: result[best].words + result[best + 1].words, big: result[best].big || result[best + 1].big)
            result.replaceSubrange(best...(best + 1), with: [joined])
        }
        // The hero is the word that means something, or else one of middling length, preferably near the end of the line.
        var hero = 0
        var top = -Double.infinity
        var first = 0
        for (index, draft) in result.enumerated() {
            let own = first..<(first + draft.words.count)
            first += draft.words.count
            guard draft.big else { continue }
            var score: Double = 10 - abs(Double(draft.text.count) - 6) + Double(index) * 0.6
            if own.contains(where: { marks[$0] != nil && marks[$0]?.act != .strike }) { score += 5 }
            if score > top { top = score; hero = index }
        }
        if !result.isEmpty { result[hero].hero = true }
        return result
    }

    /// The whole line in rows of about the same length, for one calm size.
    private static func even(_ words: [String], _ marks: [Int: WordMark]) -> [Draft] {
        let total = words.reduce(0) { $0 + $1.count + 1 }
        let rows = total < 14 ? 1 : (total < 34 ? 2 : (total < 60 ? 3 : 4))
        let enough: Double = Double(total) / Double(rows)
        var result: [Draft] = []
        var row: [String] = []
        var used = 0
        for (index, word) in words.enumerated() {
            row.append(word)
            used += word.count + 1
            let isLast = index == words.count - 1
            // Breaks where the row comes closest to its share, and never leaves a lone word behind.
            let next = isLast ? 0 : words[index + 1].count + 1
            let goal: Double = enough * Double(result.count + 1)
            let isFull = Double(used) + Double(next) / 2 >= goal && words.count - index != 2
            if isLast || (isFull && result.count < rows - 1) {
                result.append(Draft(words: row, big: true))
                row = []
            }
        }
        var first = 0
        var hero = 0
        for (index, draft) in result.enumerated() {
            if (first..<(first + draft.words.count)).contains(where: { marks[$0] != nil }) { hero = index }
            first += draft.words.count
        }
        if !result.isEmpty { result[hero].hero = true }
        return result
    }

    /// A whole line in one outline.
    private static func sentence(_ text: String, _ face: NSFont, spacing: Double = 0) -> TitleRow? {
        var path = Path()
        for letter in outline(text.uppercased(), face, spacing: spacing).letters {
            path.addPath(letter.path, transform: CGAffineTransform(translationX: CGFloat(letter.x), y: 0))
        }
        let box = path.boundingRect
        return box.width > 1 && box.height > 1 ? TitleRow(path: path, box: box) : nil
    }

    static func credits(_ name: String, _ artist: String, _ voice: Voice) -> [TitleRow] {
        [sentence(name, font(voice.big, .black), spacing: 6), sentence(artist, font(voice.small, .medium), spacing: 22)].compactMap { $0 }
    }

    /// Collects the chorus lines, and tells every line from the second chorus on how many were sung before it.
    static func remember(_ lines: [LyricLine], _ blocks: inout [WallBlock]) -> [TitleRow] {
        var result: [TitleRow] = []
        var round = 0
        for index in blocks.indices where !blocks[index].isBreak && blocks[index].part == .chorus {
            if blocks[index].opensChorus || round == 0 { round += 1 }
            if round >= 2 { blocks[index].recalls = result.count }
            if let row = sentence(lines[index].text, font(blocks[index].direction.voice.big, .black)) { result.append(row) }
        }
        return result
    }

    /// The title of the song in rows, to fill the screen at the start.
    static func title(_ name: String, _ voice: Voice) -> [TitleRow] {
        let face = font(voice.big, .black)
        return TitleSplitter.lines(name).compactMap { line in
            var path = Path()
            for letter in outline(line.uppercased(), face, spacing: 0).letters {
                path.addPath(letter.path, transform: CGAffineTransform(translationX: CGFloat(letter.x), y: 0))
            }
            let box = path.boundingRect
            return box.width > 1 && box.height > 1 ? TitleRow(path: path, box: box) : nil
        }
    }

    private static func font(_ names: [String], _ fallback: NSFont.Weight) -> NSFont {
        for name in names { if let font = NSFont(name: name, size: 100) { return font } }
        return NSFont.systemFont(ofSize: 100, weight: fallback)
    }

    private static func block(_ line: LyricLine, _ index: Int, _ english: Bool, _ cue: Cue, _ direction: Direction) -> WallBlock {
        if line.text.isEmpty {
            return WallBlock(rows: [], words: 1, start: line.time, width: 1000, height: 500, isBreak: true)
        }
        let words = line.text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let marks = Pictures.find(words.map(bare), english: english, most: direction.acts)
        let layout = direction.composition
        let isEven = layout == .even
        let pieces = isEven ? even(words, marks) : drafts(words, marks)
        let heavy = font(direction.voice.big, .black)
        let script = font(["SnellRoundhand-Black", "Noteworthy-Bold"], .bold)
        let thin = font(direction.voice.small, .medium)
        var rows: [WallRow] = []
        var y: Double = 0
        var count = 0
        var gap: Double = 0
        var hasScript = !direction.hasScript || isEven
        // Calm lines have one size, which the longest row decides.
        let widest: Double = isEven ? (pieces.map { outline($0.text.uppercased(), heavy, spacing: 0).width }.max() ?? 1) : 1
        let sides: Double = layout == .solid ? 1000 : 940

        for (number, draft) in pieces.enumerated() {
            let latin = draft.text.unicodeScalars.allSatisfy { $0.value < 0x250 || (0x2010...0x2027).contains($0.value) }
            let own = count..<(count + draft.words.count)
            let isMarked = own.contains { marks[$0] != nil }
            // At most one word of a line is written by hand, and it says something.
            let fancy = latin && !hasScript && !isMarked && draft.big && !draft.hero && draft.words.count == 1
                && draft.text.count >= 4 && draft.text.count <= 10
            if fancy { hasScript = true }
            let text = fancy ? draft.text.lowercased() : draft.text.uppercased()
            let face = fancy ? script : (draft.big ? heavy : thin)
            let special: [Int: LetterMark] = draft.big ? letterMarks(text, own.map { marks[$0] }) : [:]
            var shape = outline(text, face, spacing: 0, special)
            let tallest: Double = draft.hero ? 330 : (draft.big ? (layout == .solid ? 300 : 210) : 60)
            var scale: Double = min(sides / max(shape.width, 1), tallest / max(shape.height, 1))
            if isEven { scale = min(sides / max(widest, 1), 150 / max(shape.height, 1)) }
            if !draft.big && latin && text.count > 3 {
                // Small words are spread out a little towards the edges of the block, but never so far that they fall apart.
                let room: Double = (sides / scale - shape.width) / Double(text.count - 1)
                shape = outline(text, face, spacing: min(max(room, 0), 26))
            }
            let height = shape.height * scale
            if number > 0 { y += gap }
            y += height
            var row = WallRow(letters: shape.letters, y: y, width: shape.width * scale, height: height, scale: scale, firstWord: count)
            row.isHero = draft.hero && !isEven
            row.face = face.fontName
            if isEven {
                row.ink = draft.hero && isMarked ? .accent : .light
            } else if draft.hero, cue.singer != 0 {
                row.ink = cue.singer == 1 ? .light : .accent          // in a duet everyone has a colour
            } else if draft.hero {
                row.ink = cue.part == .chorus || cue.scene % 2 == 0 ? .light : .accent
            } else {
                row.ink = fancy ? .light : (draft.big ? .middle : .soft)
            }
            row.entrance = fancy ? .write : (draft.hero ? direction.hero : (draft.big ? direction.support : direction.small))
            if !shape.letters.contains(where: { $0.mark != nil }) {
                var whole = Path()
                for letter in shape.letters {
                    whole.addPath(letter.path, transform: CGAffineTransform(translationX: CGFloat(letter.x), y: 0))
                }
                row.whole = whole
            }
            rows.append(row)
            // Handwriting and other scripts reach below the line.
            gap = fancy ? 56 : (latin ? (layout == .solid ? 26 : 34) : 34 + height * 0.35)
            if isEven { gap = max(gap, height * 0.34) }
            count += draft.words.count
        }

        let still = rows.indices.filter { rows[$0].whole != nil && rows[$0].height > 70 }
        if let window = still.first(where: { rows[$0].isHero }) ?? still.max(by: { rows[$0].width * rows[$0].height < rows[$1].width * rows[$1].height }) {
            rows[window].isWindow = true
        }
        var width = rows.map(\.width).max() ?? 100
        let steps = layout == .rising || layout == .falling
        if steps { width *= 1.12 }
        let total = max(y, 100)
        for number in rows.indices {
            let part: Double = rows.count > 1 ? Double(number) / Double(rows.count - 1) : 0.5
            let side: Double
            switch layout {
            case .left: side = 0
            case .right: side = 1
            case .centre, .solid, .even: side = 0.5
            case .rising: side = 1 - part
            case .falling: side = part
            }
            rows[number].x = (width - rows[number].width) * side - width / 2
            rows[number].y -= total / 2
        }
        return WallBlock(rows: rows, words: max(count, 1), start: line.time, width: width, height: total)
    }

    /// What each letter of a row does, by its place in the text.
    private static func letterMarks(_ text: String, _ marks: [WordMark?]) -> [Int: LetterMark] {
        var result: [Int: LetterMark] = [:]
        var offset = 0
        for (index, word) in text.split(separator: " ", omittingEmptySubsequences: false).enumerated() {
            let letters = Array(word)
            let first = letters.firstIndex { $0.isLetter || $0.isNumber } ?? 0
            let last = letters.lastIndex { $0.isLetter || $0.isNumber } ?? 0
            let mark = index < marks.count ? marks[index] : nil
            for (number, letter) in letters.enumerated() {
                if let mark, number >= first, number <= last {
                    result[offset] = LetterMark(icon: number - first == mark.letter ? mark.icon : nil, act: mark.act,
                                                place: number - first, of: last - first + 1)
                }
                offset += String(letter).utf16.count
            }
            offset += 1
        }
        return result
    }

    /// Tells every letter of an acting word how far into the word it stands, and how long the word is.
    private static func measureWords(_ letters: inout [WallLetter]) {
        var first = 0
        while first < letters.count {
            guard let mark = letters[first].mark else { first += 1; continue }
            var last = first
            var place = mark.place
            while last + 1 < letters.count, let next = letters[last + 1].mark, next.place > place {
                last += 1
                place = next.place
            }
            let start: Double = letters[first].x
            let long: Double = letters[last].x + letters[last].width - start
            for index in first...last {
                let left: Double = letters[index].x - start
                letters[index].mark?.left = left
                letters[index].mark?.long = long
                letters[index].mark?.isLast = index == last
            }
            first = last + 1
        }
    }

    /// Letter outlines at 100 points. CoreText picks another font by itself for scripts this one doesn't have.
    private static func outline(_ text: String, _ font: NSFont, spacing: Double,
                                _ marks: [Int: LetterMark] = [:]) -> (letters: [WallLetter], width: Double, height: Double) {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        guard let runs = CTLineGetGlyphRuns(line) as? [CTRun] else { return ([], 100, 70) }
        var letters: [WallLetter] = []
        var number = 0
        var tallest: Double = 0
        var origin: [Int] = []
        var wordOf: [Int: Int] = [:]
        var unit = 0
        var word = 0
        for letter in text {
            if letter == " " { word += 1 }
            for _ in 0..<String(letter).utf16.count { wordOf[unit] = word; unit += 1 }
        }
        var pushed: Double = 0             // a picture is often wider than the letter it stands for
        for run in runs {
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else { continue }
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var places = [CGPoint](repeating: .zero, count: count)
            var sizes = [CGSize](repeating: .zero, count: count)
            let all = CFRange(location: 0, length: 0)
            CTRunGetGlyphs(run, all, &glyphs)
            CTRunGetPositions(run, all, &places)
            CTRunGetAdvances(run, all, &sizes)
            var origins = [CFIndex](repeating: 0, count: count)
            CTRunGetStringIndices(run, all, &origins)
            let attributes = CTRunGetAttributes(run) as NSDictionary
            let found = attributes[kCTFontAttributeName as String] as? NSFont
            let used = (found ?? font) as CTFont
            for index in 0..<count {
                let extra = Double(number) * spacing + pushed
                number += 1
                let mark = marks[origins[index]]
                if let icon = mark?.icon {
                    let picture = IconShapes.path(icon, height: Double(font.capHeight))
                    letters.append(WallLetter(path: picture.path, x: Double(places[index].x) + extra + 3, width: picture.width, mark: mark))
                    origin.append(origins[index])
                    pushed += picture.width + 6 - Double(sizes[index].width)
                    continue
                }
                guard let shape = CTFontCreatePathForGlyph(used, glyphs[index], nil), !shape.isEmpty else { continue }
                // Font outlines point up, the screen points down.
                let flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: -places[index].y)
                let path = Path(shape).applying(flip)
                tallest = max(tallest, -Double(path.boundingRect.minY))
                letters.append(WallLetter(path: path, x: Double(places[index].x) + extra, width: Double(sizes[index].width), mark: mark))
                origin.append(origins[index])
            }
        }
        let width = Double(CTLineGetTypographicBounds(line, nil, nil, nil)) + spacing * Double(max(number - 1, 0)) + pushed
        measureWords(&letters)
        // Which word a letter is in, so that every word can arrive when it is sung.
        for index in letters.indices {
            letters[index].word = wordOf[origin[index]] ?? 0
            let isSame = index > 0 && letters[index - 1].word == letters[index].word
            letters[index].place = isSame ? letters[index - 1].place + 1 : 0
        }
        let height = text.allSatisfy(\.isASCII) ? Double(font.capHeight) : max(tallest, 40)
        return (letters, max(width, 1), max(height, 1))
    }
}

// MARK: Drawing

struct WordShow: View {
    @ObservedObject var music: MusicModel
    let meter: MeterModel
    let wall: WordWall
    let moving: Bool

    var body: some View {
        GeometryReader { geometry in show(geometry.size) }
    }

    /// Half the pictures when the Mac has to save power or is too hot.
    private static var pace: Double {
        let state = ProcessInfo.processInfo
        let mustSave = state.isLowPowerModeEnabled || state.thermalState == .serious || state.thermalState == .critical
        return mustSave ? 1.0 / 30.0 : 1.0 / 60.0
    }

    private func show(_ size: CGSize) -> some View {
        TimelineView(.animation(minimumInterval: moving ? Self.pace : 0.25, paused: !music.isPlaying)) { context in
            let beat = meter.beat(at: context.date, playing: music.isPlaying && moving)
            let blocks = prepared()
            // A touch early, because a word that lands late feels wrong.
            let time = wall.steady(music.position()) + 0.12
            let cover = music.coverInks
            let count = moving ? wall.listen(beat, at: context.date) : BeatCount()
            let palette = wall.palette.turned(count.swaps)
            let now = blocks.last(where: { $0.start <= time }) ?? blocks.first
            // Everything stays a little smaller, so that the big moment really is one.
            let written: Double = (now?.mood.force ?? 1) * (now?.part.force ?? 1) * (now?.isPeak == true ? 1.4 : 0.92)
            let force = min(BeatCount.strength * written * (0.7 + 0.5 * count.energy), 0.75)      // quiet parts of the music move less
            let painter = WallPainter(size: size, blocks: blocks, echoes: wall.echoes, title: wall.title, time: time, cover: cover, palette: palette, bass: beat.bass,
                                      bands: beat.bands, spectrum: beat.spectrum, moving: moving, count: count, force: force, film: wall.film.picture(music.artwork),
                                      memory: wall.memory, credits: wall.credits, duration: music.track?.duration ?? 0)
            ZStack {
                Canvas { canvas, _ in painter.paint(canvas) }
                .mask(PasswordWindow(wall: wall))
                if moving {
                    // The same waves as the other looks, in the colours of the current scene.
                    let rim = painter.rim
                    let clock = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000)
                    Canvas { canvas, size in
                        if rim.glows { canvas.blendMode = .plusLighter }
                        MusicShapes.ribbons(canvas, size, clock, beat, rim.colors)
                    }
                    .opacity(1 - smooth((painter.ending ?? 0) / 2.5))
                }
            }
        }
    }

    private func prepared() -> [WallBlock] {
        wall.prepare(music.track, music.lyrics)
        if moving { wall.settle(at: music.position()) }
        return wall.blocks
    }
}

/// Where the words sit, as a share of the height. A little low, to leave the top to the player and clock.
private let wallMiddle: CGFloat = 0.54

/// Covers the whole screen, and opens softly around the password when someone touches the keyboard or trackpad.
/// Runs on its own clock, so that it also works while the music is paused.
struct PasswordWindow: View {
    let wall: WordWall

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.15)) { context in
            let open = wall.wantsPassword(at: context.date)
            GeometryReader { geometry in
                ZStack {
                    Color.black
                    EllipticalGradient(stops: [.init(color: .black, location: 0.5), .init(color: .clear, location: 1)], center: .center)
                        .frame(width: 500, height: 270)
                        .position(x: geometry.size.width / 2, y: geometry.size.height * 0.91)
                        .opacity(open ? 1 : 0)
                        .blendMode(.destinationOut)
                }
                .compositingGroup()
            }
            .animation(.easeInOut(duration: 0.3), value: open)
        }
    }
}

func limited(_ value: Double) -> Double { min(max(value, 0), 1) }
func slowing(_ value: Double) -> Double {
    let left = 1 - limited(value)
    return 1 - left * left * left
}
func smooth(_ value: Double) -> Double {
    let x = limited(value)
    if x < 0.5 { return 4 * x * x * x }
    let left = 2 - 2 * x
    return 1 - left * left * left / 2
}
/// Goes a little too far, then settles.
func springy(_ value: Double) -> Double {
    let x = limited(value) - 1
    return 1 + 2.9 * x * x * x + 1.9 * x * x
}

struct WallPainter {
    let size: CGSize
    let blocks: [WallBlock]
    let echoes: [WallEcho]
    let title: [TitleRow]
    let time: Double
    let cover: [Ink]
    let palette: Palette
    let bass: Double
    let bands: [Double]
    let spectrum: [Double]
    let moving: Bool
    let count: BeatCount
    let force: Double
    let film: CoverFilm.Picture?
    let memory: [TitleRow]
    let credits: [TitleRow]
    let duration: Double

    struct Camera { var x, y, angle, zoom: Double }

    func paint(_ canvas: GraphicsContext) {
        song(canvas)
        finish(canvas)
    }

    private func song(_ canvas: GraphicsContext) {
        guard !blocks.isEmpty else {
            ground(canvas, 0, .plain, .plain, Camera(x: 0, y: 0, angle: 0, zoom: 1))
            return
        }
        let current = max(blocks.lastIndex { $0.start <= time } ?? 0, 0)
        let gone = time - blocks[current].start
        // Airy scenes are pushed in and out by a quick pan.
        let isNear = blocks[current].airy != nil || (current > 0 && blocks[current - 1].airy != nil)
        guard moving, current > 0, isNear, gone < 0.5 else {
            show(canvas, current)
            // The equalizer isn't completely gone yet when the singing starts. It lies above the words.
            if moving, current > 0, blocks[current - 1].isBreak { passageEnd(canvas, current) }
            return
        }
        // Between posters, every second change is a shutter of colour. The others pan, so that neither gets old.
        let isPoster = blocks[current].airy?.scene.isPoster ?? false
        let previous = blocks[current].start - blocks[current - 1].start
        if isPoster, current % 2 == 0, previous > 1.2 {
            show(canvas, gone < Self.shutterTurn ? current - 1 : current)
            shutter(canvas, gone, current)
            return
        }
        let part: Double = slowing(gone / 0.5)
        // The pan goes the way the director sends the camera, so that a section flows in one direction.
        let move = blocks[current].direction.move
        let sideways = move != .down && move != .up
        let way: Double = move == .down || move == .across ? 1 : -1
        let reach: Double = sideways ? Double(size.width) : Double(size.height)
        for (index, shift) in [(current - 1, -part * way * reach), (current, (1 - part) * way * reach)] {
            var pane = canvas
            pane.translateBy(x: sideways ? CGFloat(shift) : 0, y: sideways ? 0 : CGFloat(shift))
            pane.clip(to: Path(CGRect(origin: .zero, size: size)))
            show(pane, index)
        }
    }

    /// The whole screen while this line is sung.
    private func show(_ canvas: GraphicsContext, _ current: Int) {
        if blocks[current].airy != nil {
            airy(canvas, current)
            return
        }
        let age = time - blocks[current].start
        let view = camera(current, age)

        // A new scene opens as a growing circle.
        let scene = blocks[current].scene
        let mood = blocks[current].mood
        let part = blocks[current].part
        let before = blocks[max(current - 1, 0)].scene
        let afterBreak = current > 0 && blocks[current - 1].isBreak
        let opens = moving && age < 0.6 && current > 0 && blocks[current - 1].airy == nil
            && !(afterBreak && passage(current) == .curtain)          // the curtain hides the change
        if blocks[current].isBreak {
            rest(canvas, current, age)
            return
        }
        if opens, afterBreak || scene != before {
            if afterBreak {
                restGround(canvas, current - 1)
            } else {
                ground(canvas, before, blocks[max(current - 1, 0)].mood, blocks[max(current - 1, 0)].part, view)
            }
            ground(circle(canvas, age), scene, mood, part, view)
        } else {
            ground(canvas, scene, mood, part, view)
        }
        let colors = palette.colors(cover, scene, mood, part)
        if count.silence > 0.01 {          // the music is cut off: everything goes dark but one small word
            canvas.fill(Path(CGRect(x: -2, y: -2, width: size.width + 4, height: size.height + 4)), with: .color(.black.opacity(0.85 * count.silence)))
        }
        if moving, !EchoPainter.isShowing(echoes, at: time) { recall(canvas, current, colors.middle, 1 - count.silence) }
        echo(canvas, colors, isAlone: false)
        if moving {
            burst(canvas, colors, age: count.sinceDrop, power: count.dropPower, seed: count.drops)
            if blocks[current].opensChorus, count.sinceDrop > 1.5 { burst(canvas, colors, age: age, power: blocks[current].isPeak ? 1 : 0.6, seed: current + 500) }
        }

        guard moving, EchoPainter.isShowing(echoes, at: time) else {
            sing(canvas, view, current, age, afterBreak)
            return
        }
        // A soft dark patch lifts the words off the background vocals. A real shadow would cost far more.
        var patch = canvas
        patch.translateBy(x: size.width / 2, y: size.height * wallMiddle)
        patch.scaleBy(x: CGFloat(blocks[current].width * view.zoom * 0.72), y: CGFloat(blocks[current].height * view.zoom * 0.85))
        let dark = Gradient(stops: [.init(color: .black.opacity(0.66), location: 0), .init(color: .black.opacity(0.58), location: 0.55),
                                    .init(color: .black.opacity(0), location: 1)])
        patch.fill(Path(ellipseIn: CGRect(x: -1, y: -1, width: 2, height: 2)),
                   with: .radialGradient(dark, center: .zero, startRadius: 0, endRadius: 1))
        sing(canvas, view, current, age, afterBreak)
    }

    /// The line that is being sung, and what is left of the ones before it.
    private func sing(_ canvas: GraphicsContext, _ view: Camera, _ current: Int, _ age: Double, _ afterBreak: Bool) {
        var words = canvas
        look(&words, view, depth: 1)
        // After a break, the lines from before it have been gone for a while.
        for index in (afterBreak ? current : max(current - 2, 0))...current where blocks[index].airy == nil {
            let strength: Double
            if index == current {
                strength = 1
            } else if index == current - 1 {
                strength = 1 - 0.66 * smooth(age / 0.6)         // the eye belongs to the new line
            } else {
                strength = 1 - smooth(age / 0.35)      // two lines back could be in the way, so it goes
            }
            let seen: Double = index == current ? strength : strength * (1 - count.silence)
            if seen > 0.02 { draw(index, seen, isCurrent: index == current, words) }
        }
        let part = arrived(current, age)
        if moving, part < 1 { glide(words, current, part) }
    }

    private func circle(_ canvas: GraphicsContext, _ age: Double) -> GraphicsContext {
        var opening = canvas
        let reach = CGFloat(smooth(age / 0.6)) * hypot(size.width, size.height) * 0.62
        opening.clip(to: Path(ellipseIn: CGRect(x: size.width / 2 - reach, y: size.height * wallMiddle - reach,
                                                width: reach * 2, height: reach * 2)))
        return opening
    }

    /// The background vocals, behind everything that is sung in front.
    private func echo(_ canvas: GraphicsContext, _ colors: WallColors, isAlone: Bool) {
        EchoPainter(size: size, time: time, moving: moving, swell: 0.3 * force * count.punch + 0.2 * count.blast, color: colors.middle,
                    isAlone: isAlone).paint(echoes, canvas)
    }

    // MARK: Shapes for the parts without singing

    /// The camera stays where the last line was and drifts along slowly.
    func restView(_ index: Int) -> Camera {
        var view = Camera(x: 0, y: 0, angle: 0, zoom: Double(size.width) / 1280 * slam)
        if index > 0 { view = camera(index - 1, time - blocks[index - 1].start) }
        if moving { view.x += (time - blocks[index].start) * 22 }
        return view
    }

    private func rest(_ canvas: GraphicsContext, _ index: Int, _ age: Double) {
        let block = blocks[index]
        let view = restView(index)
        let colors = palette.colors(cover, block.scene, block.mood, block.part)
        restGround(canvas, index)
        echo(canvas, colors, isAlone: true)
        guard moving else {
            dance(canvas, index)
            return
        }
        burst(canvas, colors, age: count.sinceDrop, power: count.dropPower, seed: count.drops)
        // What can't turn into a shape fades: the line before the last one.
        let left: Double = 1 - smooth(age / 0.35)
        if left > 0.02, index > 1, !blocks[index - 2].isBreak, blocks[index - 1].airy == nil, blocks[index - 2].airy == nil {
            var words = canvas
            look(&words, view, depth: 1)
            draw(index - 2, left * 0.5, isCurrent: false, words)
        }
        neonOrShapes(canvas, index)
    }

    /// The background of the last scene, darker, so that the bars can glow.
    private func restGround(_ canvas: GraphicsContext, _ index: Int) {
        let block = blocks[index]
        ground(canvas, block.scene, block.mood, block.part, restView(index))
        guard moving else { return }
        let age: Double = time - block.start
        let isCurtain = index > 0 && blocks[index - 1].airy == nil && passage(index - 1) == .curtain
        var dark: Double = 0.94 * (isCurtain ? (age < Self.shutting ? 0 : 1) : smooth(age / 0.5))
        if let end = titleEnd(index) { dark = 0.94 * smooth((time - end + 0.45) / 0.6) }          // the title stands on the plain wall
        if let end = titleEnd(index), index + 1 < blocks.count, blocks[index + 1].start == end { dark = 0 }
        canvas.fill(Path(CGRect(x: -2, y: -2, width: size.width + 4, height: size.height + 4)), with: .color(.black.opacity(dark)))
    }

    /// The neon equalizer, or flat shapes when nothing may move.
    private func neonOrShapes(_ canvas: GraphicsContext, _ index: Int) {
        if moving { neon(canvas, index) } else { dance(canvas, index) }
    }

    /// The colours for the waves around the screen, and whether they may glow. Light can't glow on a pale ground.
    var rim: (colors: [Color], glows: Bool) {
        guard let now = blocks.lastIndex(where: { $0.start <= time }) ?? blocks.indices.first else { return ([.white], true) }
        let block = blocks[now]
        if let scene = block.airy?.scene {
            let airy = AiryColors(cover: cover, mood: block.mood, step: count.swaps % 3)
            if scene.isPoster { return ([airy.accent, airy.second, airy.pale], true) }
            return (scene.isSolid ? [airy.pale, airy.soft, airy.tint] : [airy.main, airy.soft, airy.main], false)
        }
        let colors = palette.colors(cover, block.scene, block.mood, block.part)
        return ([colors.accent, colors.middle, colors.light], true)
    }

    /// Where a row is on the wall.
    private func spread(_ block: WallBlock, _ row: WallRow) -> CGAffineTransform {
        CGAffineTransform(translationX: CGFloat(block.x), y: CGFloat(block.y))
            .rotated(by: CGFloat(block.angle))
            .translatedBy(x: CGFloat(row.x), y: CGFloat(row.y))
    }

    struct Flyer {
        var rings: [[CGPoint]]
        var color: Color
        /// When it is completely a letter.
        var lands: Double = 0
    }

    /// The letters of a line at their places on the screen.
    func flyers(_ index: Int, _ view: Camera) -> [Flyer] {
        let block = blocks[index]
        let colors = palette.colors(cover, block.scene, block.mood, block.part)
        let screen = matrix(view, depth: 1)
        var result: [Flyer] = []
        for row in block.rows {
            let place = spread(block, row).concatenating(screen)
            for (number, letter) in row.letters.enumerated() where !letter.rings.isEmpty {
                let spot = place.translatedBy(x: CGFloat(letter.x * row.scale), y: 0)
                    .scaledBy(x: CGFloat(row.scale), y: CGFloat(row.scale))
                result.append(Flyer(rings: letter.rings.map { ring in ring.map { $0.applying(spot) } },
                                    color: ink(letter, row, number, colors), lands: block.start))
            }
        }
        return result
    }

    /// A picture stands out from the letters around it.
    private func ink(_ letter: WallLetter, _ row: WallRow, _ number: Int, _ colors: WallColors) -> Color {
        guard letter.mark?.icon != nil else { return colors.color(row.ink, number) }
        return colors.color(row.ink == .accent ? .light : .accent, number)
    }

    private func dance(_ canvas: GraphicsContext, _ index: Int) {
        let block = blocks[index]
        let age: Double = time - block.start
        let next = index + 1
        let hasNext = moving && next < blocks.count
        let until: Double = hasNext ? blocks[next].start - time : 1000
        // There are as many shapes as the next line has letters, if that looks good.
        let letters: Int = next < blocks.count ? blocks[next].rows.reduce(0) { $0 + $1.letters.count } : 26
        let number: Int = min(max(letters, 14), 36)
        let coming: [Flyer] = until < 0.8 && blocks[next].airy == nil ? flyers(next, camera(next, max(-until, 0))) : []
        if until < 0, (coming.map(\.lands).max() ?? 0) < time { return }
        let leaving: [Flyer] = moving && index > 0 && age < 1.1 && blocks[index - 1].airy == nil ? flyers(index - 1, restView(index)) : []

        let colors = palette.colors(cover, block.scene, block.mood, block.part)
        let inks = [colors.accent, colors.light, colors.middle, colors.soft]
        let part: Double = count.count % 4 == 0 ? slowing(count.since / 0.45) : 1
        let stage = ShapeStage(size: size, middle: Double(wallMiddle), number: number, bands: bands,
                               clock: moving ? count.flow : 0, turn: count.count / 4, part: part,
                               punch: force * count.punch, blast: count.blast, tension: count.tension)
        // Shapes whose word comes later make room for the words that are already there.
        let apart: Double = smooth((0.3 - until) / 0.6)
        let shapes: [DancingShape] = (0..<number).map { index in
            var shape = stage.shape(index)
            let middleX = Double(size.width) / 2
            let middleY = Double(size.height * wallMiddle)
            shape.x = middleX + (shape.x - middleX) * (1 + 0.5 * apart)
            shape.y = middleY + (shape.y - middleY) * (1 + 0.5 * apart)
            shape.half *= 1 - 0.4 * apart
            return shape
        }

        for (index, shape) in shapes.enumerated() {
            var shape = shape
            if moving {
                if index < leaving.count {
                    if melted(index, age) < 1 { continue }                      // still a letter of the last line
                } else {
                    shape.half *= max(springy((age - Double(index) * 0.02) / 0.5), 0)
                }
                if until < 0.8 {
                    if index < coming.count {
                        let last = index + (coming.count - 1 - index) / number * number     // several letters can share a shape
                        if time > coming[last].lands - 0.65 { continue }
                    } else {
                        shape.half *= 1 - smooth((0.5 - until) / 0.5)
                    }
                }
            }
            if shape.half > 0.3 { canvas.fill(shape.path, with: .color(inks[index % 4])) }
        }
        for (index, letter) in leaving.enumerated() {
            let part: Double = 1 - melted(index, age)
            if part > 0 { paint(letter, part, shapes[index % number], inks[index % number % 4], canvas) }
        }
        for (index, letter) in coming.enumerated() {
            let part: Double = smooth((time - letter.lands + 0.65) / 0.65)
            if part > 0, time < letter.lands { paint(letter, part, shapes[index % number], inks[index % number % 4], canvas) }
        }
    }

    /// How far a letter of the last line has turned into a shape.
    private func melted(_ letter: Int, _ age: Double) -> Double {
        smooth((age - min(Double(letter) * 0.012, 0.35)) / 0.7)
    }

    private func paint(_ letter: Flyer, _ part: Double, _ shape: DancingShape, _ ink: Color, _ canvas: GraphicsContext) {
        let path = shape.path(towards: letter.rings, part)
        canvas.fill(path, with: .color(ink))
        canvas.fill(path, with: .color(letter.color.opacity(part)))
    }

    // MARK: Camera

    private func zoom(_ block: WallBlock) -> Double {
        let wide = Double(size.width) * 0.68 / max(block.width, 1)
        let isAlone = block.rows.count == 1              // a single word needs air around it
        let tall = Double(size.height) * (isAlone ? 0.27 : 0.5) / max(block.height, 1)
        let most: Double = min(Double(size.width) * 0.84 / max(block.width, 1), Double(size.height) * (isAlone ? 0.32 : 0.6) / max(block.height, 1))
        return min(min(wide, tall, Double(size.width) / 870) * block.part.room * block.direction.room, most)
    }

    /// The whole screen slams closer on a kick, backs away while the drums are missing, and bursts open when they return.
    private var slam: Double {
        let hit: Double = 1 + 0.14 * force * count.punch + 0.12 * count.blast
        return hit * (1 - 0.3 * count.tension) * (1 - 0.42 * count.silence)
    }

    func camera(_ index: Int, _ age: Double) -> Camera {
        let here = blocks[index]
        let goal = aim(here)
        guard index > 0, moving else { return Camera(x: goal.x, y: goal.y, angle: here.angle, zoom: zoom(here)) }
        let from = blocks[index - 1]
        let near: Double = zoom(here) * creep(here, age)
        if from.isBreak || from.airy != nil {           // nothing to travel from, so the camera is already there
            return Camera(x: goal.x, y: goal.y, angle: here.angle, zoom: near * slam)
        }
        let gap: Double = here.start - from.start
        let part: Double = arrived(index, age)
        let origin = aim(from)
        func between(_ a: Double, _ b: Double) -> Double { a + (b - a) * part }
        let dip: Double = here.direction.move == .swing ? 0.14 : 0.045
        let pullBack: Double = 1 - dip * sin(Double.pi * part)
        // Starts from where the last line had crept to. Starting from its first size would be a jolt.
        let far: Double = zoom(from) * creep(from, gap)
        return Camera(x: between(origin.x, goal.x), y: between(origin.y, goal.y), angle: between(from.angle, here.angle),
                      zoom: exp(between(log(far), log(near))) * pullBack * slam)
    }

    /// How far the camera has come on its way to a line, from 0 to 1.
    private func arrived(_ index: Int, _ age: Double) -> Double {
        guard index > 0, !blocks[index - 1].isBreak, blocks[index - 1].airy == nil else { return 1 }
        let here = blocks[index]
        let travel: Double = max(min(here.direction.travel, (here.start - blocks[index - 1].start) * 0.6), 0.12)
        // Leaves gently, is fast early and lands softly, so that the words can be read while they are sung.
        let left: Double = 1 - limited(age / travel)
        return left <= 0 ? 1 : eased(1 - pow(left, 1.7))
    }

    /// Where the camera looks to have a line in the middle, or on the side of its singer.
    private func aim(_ block: WallBlock) -> (x: Double, y: Double) {
        guard block.singer != 0 else { return (block.x, block.y) }
        let free: Double = max(Double(size.width) * 0.92 / zoom(block) - block.width, 0) / 2
        let aside: Double = min(Double(size.width) * 0.11 / zoom(block), free) * (block.singer == 1 ? 1 : -1)
        return (block.x + cos(block.angle) * aside, block.y + sin(block.angle) * aside)
    }

    private func creep(_ block: WallBlock, _ age: Double) -> Double { exp(block.direction.drift * min(max(age, 0), 8)) }
    private func eased(_ value: Double) -> Double {
        let x = limited(value)
        return x * x * x * (x * (x * 6 - 15) + 10)
    }

    private func look(_ canvas: inout GraphicsContext, _ view: Camera, depth: Double) {
        canvas.concatenate(matrix(view, depth: depth))
    }

    /// From the wall to the screen.
    private func matrix(_ view: Camera, depth: Double) -> CGAffineTransform {
        var result = CGAffineTransform(translationX: size.width / 2, y: size.height * wallMiddle)
        let shake: Double = force * count.punch + 0.35 * count.blast
        if shake > 0.002 {
            let unit = Double(size.width) / 1280
            let x: Double = sin(count.kick * 95) * 11 * shake * unit
            let y: Double = cos(count.kick * 80) * 8 * shake * unit
            result = result.translatedBy(x: CGFloat(x), y: CGFloat(y))
            result = result.rotated(by: CGFloat(sin(count.kick * 70) * 0.012 * shake))
        }
        let scale = CGFloat(view.zoom * depth)
        return result.rotated(by: CGFloat(-view.angle))
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: CGFloat(-view.x * depth), y: CGFloat(-view.y * depth))
    }

    // MARK: Background

    /// Flat colour with simple shapes that slide by more slowly than the words.
    private func ground(_ canvas: GraphicsContext, _ scene: Int, _ mood: Mood, _ part: SongPart, _ view: Camera) {
        let colors = palette.colors(cover, scene, mood, part)
        let clock: Double = moving ? count.flow : max(time, 0)
        let screen = Path(CGRect(origin: .zero, size: size))
        canvas.fill(screen, with: .color(colors.ground))
        canvas.fill(screen, with: .radialGradient(Gradient(colors: [colors.glow, colors.ground]),
                                                  center: CGPoint(x: size.width / 2, y: size.height * wallMiddle),
                                                  startRadius: 0, endRadius: size.width * 0.7))
        // The background ripples all the time and warps hard on a kick. The words stay straight.
        let unit: Double = Double(size.width) / 1280
        let surge: Double = count.kick < 1.5 ? min(75 * force, 24) * count.power * exp(-count.kick * 4) : 0
        let reachOfWarp: Double = moving ? (16 + surge + 14 * count.blast) * unit : 0
        let water = Turbulence(amount: reachOfWarp, grain: 0.005 / unit, time: clock)
        pools(canvas, colors, water)
        if mood != .plain {
            MoodScenery(size: size, time: clock, punch: count.punch, color: colors.shape, water: water).paint(mood, canvas)
            return
        }
        var far = canvas
        let depth = 0.6
        look(&far, view, depth: depth)
        let cell: Double = 260
        let reach: Double = Double(hypot(size.width, size.height)) * 0.62 / max(view.zoom * depth, 0.05)
        let middleX: Double = view.x * depth
        let middleY: Double = view.y * depth
        let columns = Int(((middleX - reach) / cell).rounded(.down))...Int(((middleX + reach) / cell).rounded(.up))
        let lines = Int(((middleY - reach) / cell).rounded(.down))...Int(((middleY + reach) / cell).rounded(.up))
        guard columns.count * lines.count < 2500 else { return }

        let warp = Turbulence(amount: reachOfWarp / max(view.zoom * depth, 0.05), grain: 0.004, time: clock)

        for column in columns {
            for line in lines {
                let luck = chance(column * 3 + scene, line * 7)
                let x: Double = Double(column) * cell
                let y: Double = Double(line) * cell
                let spotX: Double = x + chance(column, line + 3) * 160
                let spotY: Double = y + chance(column + 7, line) * 160
                switch scene % 3 {
                case 0:         // stars
                    let radius: Double = (2 + luck * 5) * (1 + bass * luck)
                    let spot = warp.moved(spotX, spotY)
                    far.fill(circle(Double(spot.x), Double(spot.y), radius), with: .color(colors.shape.opacity(0.35 + 0.6 * luck)))
                case 1:         // streets and buildings from above
                    far.stroke(warp.bent(Path(CGRect(x: x, y: y, width: cell, height: cell))), with: .color(colors.shape.opacity(0.4)), lineWidth: 5)
                    if luck > 0.5 {
                        let house = CGRect(x: x + 26, y: y + 26, width: luck > 0.8 ? 208 : 100, height: luck > 0.68 ? 208 : 90)
                        far.fill(warp.bent(Path(house)), with: .color(colors.shape.opacity(0.28)))
                    }
                default:        // rings and dots that breathe with the bass
                    guard luck > 0.6 else { continue }
                    let shape = warp.bent(circle(spotX, spotY, (40 + luck * 70) * (1 + bass * 0.12)))
                    if luck > 0.82 {
                        far.fill(shape, with: .color(colors.shape.opacity(0.35)))
                    } else {
                        far.stroke(shape, with: .color(colors.shape.opacity(0.45)), lineWidth: 12)
                    }
                }
            }
        }
    }

    /// Soft shapes inside each other, like oil on water, so that the warp shows in every scene.
    private func pools(_ canvas: GraphicsContext, _ colors: WallColors, _ water: Turbulence) {
        var strong = water
        strong.amount = water.amount * 1.4
        for number in 0..<5 {
            let radius: Double = Double(size.width) * (0.6 - 0.11 * Double(number)) * (1 + 0.3 * count.blast - 0.3 * count.tension)
            // Curves through a few points look just as round as many short lines.
            let points: [CGPoint] = (0..<44).map { step in
                let angle: Double = Double(step) / 44 * 2 * Double.pi
                let x: Double = Double(size.width) / 2 + cos(angle) * radius
                let y: Double = Double(size.height * wallMiddle) + sin(angle) * radius * 0.7
                return strong.moved(x, y)
            }
            func middle(_ step: Int) -> CGPoint {
                let a = points[step % 44]
                let b = points[(step + 1) % 44]
                return CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
            }
            var pool = Path()
            pool.move(to: middle(0))
            for step in 1...44 { pool.addQuadCurve(to: middle(step), control: points[step % 44]) }
            pool.closeSubpath()
            canvas.fill(pool, with: .color(colors.shape.opacity(0.13)))
        }
    }

    /// Scraps that fly out from the middle, behind the words.
    private func burst(_ canvas: GraphicsContext, _ colors: WallColors, age: Double, power: Double, seed: Int) {
        guard age >= 0, age < 1.3, power > 0 else { return }
        let unit = Double(size.width) / 1280
        let inks = [colors.accent, colors.middle, colors.light]
        let fade: Double = 1 - smooth((age - 0.45) / 0.85)
        for number in 0..<Int(70 * power) {
            let angle: Double = chance(seed, number) * 2 * Double.pi
            let far: Double = (180 + chance(seed, number + 100) * 720) * slowing(age / 1.2) * unit
            let half: Double = (4 + chance(seed, number + 200) * 13) * unit
            let turn: Double = (chance(seed, number + 300) - 0.5) * 14 * age
            var scrap = canvas
            scrap.translateBy(x: CGFloat(Double(size.width) / 2 + cos(angle) * far),
                              y: CGFloat(Double(size.height * wallMiddle) + sin(angle) * far * 0.75))
            scrap.rotate(by: .radians(angle + turn))
            scrap.opacity = fade
            let shape = number % 3 == 0 ? circle(0, 0, half) : Path(CGRect(x: -half * 1.6, y: -half * 0.5, width: half * 3.2, height: half))
            scrap.fill(shape, with: .color(inks[number % 3]))
        }
    }

    private func circle(_ x: Double, _ y: Double, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    // MARK: Words

    private func draw(_ index: Int, _ strength: Double, isCurrent: Bool, _ canvas: GraphicsContext) {
        let block = blocks[index]
        let colors = palette.colors(cover, block.scene, block.mood, block.part)
        let age: Double = moving ? time - block.start : 100
        let lands = moving && index > 0 && blocks[index - 1].isBreak         // its letters come out of the equalizer

        var place = canvas
        place.translateBy(x: CGFloat(block.x), y: CGFloat(block.y))
        place.rotate(by: .radians(block.angle))
        let isGliding = isCurrent && moving && arrived(index, age) < 1
        // A word that the next line has taken along isn't here any more.
        let taken: Carry? = index + 1 < blocks.count && blocks[index + 1].start <= time && moving ? blocks[index + 1].carry : nil
        for (number, row) in block.rows.enumerated() {
            let own: Range<Int>? = moving && block.carry?.row == number ? block.carry?.letters : nil
            let away: Range<Int>? = taken?.fromRow == number ? taken?.from : nil
            guard lands || own != nil || age > block.time(of: row.firstWord) else { continue }          // after a break the whole line is there at once
            var spot = place
            spot.translateBy(x: CGFloat(row.x), y: CGFloat(row.y))
            if isCurrent, row.isHero {          // the biggest word swells with the drum
                grow(&spot, 1 + 0.14 * force * count.punch, row.width / 2, -row.height / 2)
            }
            if number == block.rows.count - 1 {
                let wide = held(block, age)
                if wide > 1.0005 {
                    spot.translateBy(x: CGFloat(row.width / 2), y: 0)
                    spot.scaleBy(x: CGFloat(wide), y: 1)
                    spot.translateBy(x: CGFloat(-row.width / 2), y: 0)
                }
            }
            // While the music is cut off, only the biggest word stays.
            let seen: Double = row.isHero || block.direction.composition == .even ? strength : strength * (1 - count.silence)
            guard seen > 0.02 else { continue }
            draw(row, block, age, seen, isCurrent, lands, colors, spot, settledLetters: own, hidden: isGliding ? own : away)
        }
    }

    private func grow(_ canvas: inout GraphicsContext, _ amount: Double, _ x: Double, _ y: Double) {
        canvas.translateBy(x: CGFloat(x), y: CGFloat(y))
        canvas.scaleBy(x: CGFloat(amount), y: CGFloat(amount))
        canvas.translateBy(x: CGFloat(-x), y: CGFloat(-y))
    }

    /// Moves one letter around its own middle. Returns how visible it is.
    func strike(_ pose: Pose, _ half: Double, _ height: Double, _ canvas: inout GraphicsContext) -> Double {
        canvas.translateBy(x: CGFloat(half + pose.x * height), y: CGFloat(pose.y * height - height / 2))
        canvas.rotate(by: .radians(pose.turn))
        if pose.lean != 0 { canvas.concatenate(CGAffineTransform(a: 1, b: 0, c: CGFloat(-pose.lean), d: 1, tx: 0, ty: 0)) }
        canvas.scaleBy(x: CGFloat(pose.wide), y: CGFloat(pose.tall))
        canvas.translateBy(x: CGFloat(-half), y: CGFloat(height / 2))
        return pose.opacity
    }

    /// Letters leap and stretch one after another on a kick, then bounce back into place.
    private func bounce(_ letter: Int) -> Double {
        let time = count.kick - Double(min(letter, 14)) * 0.018
        guard time > 0, time < 1 else { return 0 }
        return count.power * exp(-time * 5) * cos(time * 14)
    }

    private func draw(_ row: WallRow, _ block: WallBlock, _ time: Double, _ strength: Double, _ isCurrent: Bool, _ lands: Bool,
                      _ colors: WallColors, _ canvas: GraphicsContext, settledLetters: Range<Int>?, hidden: Range<Int>?) {
        // Letters of a word follow each other closely, and every word starts when it is sung.
        let delay: Double = min(0.032, 0.3 / Double(max(row.letters.count, 1)))
        func begins(_ letter: WallLetter) -> Double {
            lands ? 0 : block.time(of: row.firstWord + letter.word) + Double(letter.place) * delay
        }
        let settled: Double = time - (row.letters.last.map(begins) ?? 0)
        // Only the biggest word answers the drum letter by letter. The others hold the picture still.
        let isPhoto = row.isWindow && row.whole != nil && showsCover(block)
        let leaps = isCurrent && row.isHero && !isPhoto && count.kick < 1 && count.power > 0.02
        let isApart = isCurrent && !isPhoto && count.blast > 0.01
        if let whole = row.whole, lands || settled > 0.8, !leaps, !isApart, hidden == nil {
            var spot = canvas
            spot.scaleBy(x: CGFloat(row.scale), y: CGFloat(row.scale))
            spot.opacity = strength
            spot.fill(whole, with: .color(colors.color(row.ink, 0)))
            if isPhoto {          // like a photo in its bath, the cover comes up in the letters
                let part: Double = smooth((lands ? time - 0.3 : settled - 0.8) / 0.7)
                develop(whole, width: row.width / row.scale, height: row.height / row.scale, colors.light, strength * part, spot)
            }
            return
        }
        var line = canvas
        if row.entrance == .slide, settled < 0.75, !lands {
            line.clip(to: Path(CGRect(x: -30, y: -row.height * 1.15, width: row.width + 60, height: row.height * 1.35)))
        }
        for (number, letter) in row.letters.enumerated() {
            if let hidden, hidden.contains(number) { continue }
            let isSettled = settledLetters?.contains(number) ?? false
            var age: Double = isSettled ? 100 : time - begins(letter)
            guard age > 0 else { continue }
            let rested: Double = lands ? age : (isSettled ? time : age - 0.5)
            if lands { age = 100 }              // it arrived as a shape, so it needs no entrance
            var spot = line
            var place: Double = letter.x * row.scale
            if isCurrent { place += (place - row.width / 2) * 0.1 * count.blast }       // a drop throws the letters apart
            spot.translateBy(x: CGFloat(place), y: 0)
            if leaps, age > 0.4 {                     // not while the letter is still arriving
                let jump = bounce(number)
                let lift: Double = 32 * force * max(jump, -0.3) * (number % 2 == 0 ? 0.6 : 1) * min(row.height / 190, 1)
                spot.translateBy(x: 0, y: CGFloat(-lift))
                spot.scaleBy(x: 1, y: CGFloat(1 + 0.16 * force * max(jump, -0.25)))
            }
            var opacity = strength
            let half: Double = letter.width * row.scale / 2
            if moving, rested > 0, let mark = letter.mark {
                if let act = mark.act { opacity *= strike(Pose.of(act, place: mark.place, of: mark.of, age: rested), half, row.height, &spot) }
                if let icon = mark.icon { opacity *= strike(Pose.of(icon, age: rested), half, row.height, &spot) }
            }

            switch row.entrance {
            case .pop:
                let size = springy(age / 0.38)
                if size < 0.02 { continue }
                spot.translateBy(x: CGFloat(half), y: CGFloat(-row.height / 2))
                spot.scaleBy(x: CGFloat(size), y: CGFloat(size))
                spot.rotate(by: .radians((1 - size) * 0.5))
                spot.translateBy(x: CGFloat(-half), y: CGFloat(row.height / 2))
            case .slide:
                spot.translateBy(x: 0, y: CGFloat((1 - slowing(age / 0.4)) * row.height * 1.25))
            case .stretch:
                let left: Double = 1 - slowing(age / 0.45)
                spot.translateBy(x: CGFloat(left * row.width * 0.8), y: 0)
                spot.scaleBy(x: CGFloat(1 + left * 4), y: 1)
            case .skew:
                let left: Double = 1 - springy(age / 0.45)
                spot.concatenate(CGAffineTransform(a: 1, b: 0, c: CGFloat(-left * 1.1), d: 1, tx: CGFloat(-left * 160), ty: 0))
                opacity *= slowing(age / 0.2)
            case .track:
                // The word draws together while it fades in, like a film title.
                let left: Double = 1 - slowing(age / 0.7)
                spot.translateBy(x: CGFloat((place + half - row.width / 2) * 0.22 * left), y: 0)
                opacity *= slowing(age / 0.55)
            case .slam:
                // Comes from close to the eye and stops dead.
                let left: Double = pow(1 - limited(age / 0.3), 3)
                let middle: Double = row.width / 2 - place
                spot.translateBy(x: CGFloat(middle), y: CGFloat(-row.height / 2))
                spot.scaleBy(x: CGFloat(1 + 0.8 * left), y: CGFloat(1 + 0.8 * left))
                spot.translateBy(x: CGFloat(-middle), y: CGFloat(row.height / 2))
                opacity *= limited(age / 0.09)
            case .write:
                break
            }

            spot.scaleBy(x: CGFloat(row.scale), y: CGFloat(row.scale))
            let color = ink(letter, row, number, colors)
            if row.entrance == .write, age < 0.75 {
                // The outline draws itself, then fills in.
                spot.opacity = strength
                spot.stroke(letter.path.trimmedPath(from: 0, to: CGFloat(max(smooth(age / 0.5), 0.001))), with: .color(color), lineWidth: 2)
                opacity *= smooth((age - 0.3) / 0.35)
            }
            perform(letter.path, letter.mark, age: rested, half: letter.width / 2, height: row.height / row.scale, color, opacity, spot)
        }
    }
}
