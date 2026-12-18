import AppKit
import CoreImage
import SwiftUI

// What makes a song more than a row of lines: the cover inside the letters, one big moment, choruses that are remembered,
// words that stay while the rest changes, silence, held notes, two singers and an ending.

// MARK: The cover inside the letters

/// The cover, brightened so that letters filled with it can still be read. Made once for each cover.
@MainActor
final class CoverFilm {
    struct Picture {
        var image: Image
        /// Its width compared with its height.
        var aspect: Double
    }
    private var source: NSImage?
    private var made: Picture?

    func picture(_ cover: NSImage?) -> Picture? {
        guard let cover else {
            source = nil
            made = nil
            return nil
        }
        if cover !== source {
            source = cover
            made = Self.lit(cover)
        }
        return made
    }

    private static func lit(_ cover: NSImage) -> Picture? {
        guard let data = cover.tiffRepresentation, let input = CIImage(data: data) else { return nil }
        let longest: CGFloat = max(input.extent.width, input.extent.height)
        guard longest > 1 else { return nil }
        let shrink: CGFloat = min(800 / longest, 1)
        let small = input.transformed(by: CGAffineTransform(scaleX: shrink, y: shrink))
        let bright = small.applyingFilter("CIGammaAdjust", parameters: ["inputPower": 0.55])
        let rich = bright.applyingFilter("CIColorControls", parameters: ["inputSaturation": 1.2, "inputBrightness": 0.05])
        guard let result = CIContext().createCGImage(rich, from: small.extent) else { return nil }
        let aspect = Double(small.extent.width) / Double(max(small.extent.height, 1))
        return Picture(image: Image(decorative: result, scale: 1), aspect: aspect)
    }
}

// MARK: Two singers

/// Some lyric files say who sings: "Anna: ..." in the text, or "[Anna]" in front of it.
enum DuetReader {
    private static let notSingers: Set<String> = ["chorus", "verse", "bridge", "intro", "outro", "hook", "pre-chorus", "refrain", "instrumental",
                                                  "interlude", "solo", "break", "post-chorus", "by", "ar", "ti", "al", "note"]
    private static let together: Set<String> = ["both", "all", "d", "together", "everyone", "v3"]

    static func read(_ lyrics: [LyricLine]) -> [LyricLine] {
        let found: [(name: String, rest: String)?] = lyrics.map(name)
        var counts: [String: Int] = [:]
        var order: [String] = []
        for case let item? in found where !together.contains(item.name) {
            if counts[item.name] == nil { order.append(item.name) }
            counts[item.name, default: 0] += 1
        }
        let singers = order.filter { (counts[$0] ?? 0) >= 2 }
        // "She said: ..." is no singer. Only two or more names that keep coming back are.
        guard singers.count >= 2, singers.count <= 6 else { return lyrics }
        var now = 0
        var result: [LyricLine] = []
        for (index, line) in lyrics.enumerated() {
            var line = line
            if let item = found[index], singers.contains(item.name) || together.contains(item.name) {
                now = singers.firstIndex(of: item.name).map { $0 % 2 + 1 } ?? 0
                let dropped = line.text.split(separator: " ").count - item.rest.split(separator: " ").count
                line.stamps = Array(line.stamps.dropFirst(max(dropped, 0)))
                line.text = item.rest
                if item.rest.isEmpty { continue }              // only says who sings next
            }
            line.singer = now
            result.append(line)
        }
        return result
    }

    private static func name(_ line: LyricLine) -> (name: String, rest: String)? {
        if !line.tag.isEmpty {
            let tag = line.tag.lowercased()
            let first = tag.split(separator: " ").first.map(String.init) ?? tag
            if notSingers.contains(first) { return nil }
            return (name: tag, rest: line.text)
        }
        guard let colon = line.text.firstIndex(of: ":") else { return nil }
        let before = line.text[..<colon].trimmingCharacters(in: .whitespaces)
        guard before.count >= 1, before.count <= 24, before.split(separator: " ").count <= 3,
              let first = before.first, first.isUppercase || before.hasPrefix("v") else { return nil }
        let name = before.lowercased()
        if notSingers.contains(name) { return nil }
        let rest = line.text[line.text.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        return (name: name, rest: rest)
    }
}

// MARK: Words that stay

/// A word that a line shares with the one before it, and where its letters are in both.
struct Carry {
    var fromRow: Int
    var from: Range<Int>
    var row: Int
    var letters: Range<Int>
}

extension Carry {
    private struct Span {
        var text: String
        var row: Int
        var letters: Range<Int>
    }

    /// - Parameters:
    ///   - old: the line before, and its words in small letters
    static func find(_ old: WallBlock, _ oldWords: [String], _ new: WallBlock, _ newWords: [String]) -> Carry? {
        let before = spans(old, oldWords)
        var best: Carry?
        var longest = 2
        for span in spans(new, newWords) where span.text.count > longest {
            guard let match = before.first(where: {
                $0.text == span.text && $0.letters.count == span.letters.count && old.rows[$0.row].face == new.rows[span.row].face
            }) else { continue }
            longest = span.text.count
            best = Carry(fromRow: match.row, from: match.letters, row: span.row, letters: span.letters)
        }
        return best
    }

    private static func spans(_ block: WallBlock, _ words: [String]) -> [Span] {
        var result: [Span] = []
        for (number, row) in block.rows.enumerated() {
            var first = 0
            while first < row.letters.count {
                var last = first
                while last + 1 < row.letters.count, row.letters[last + 1].word == row.letters[first].word { last += 1 }
                let place = row.firstWord + row.letters[first].word
                let acts = row.letters[first...last].contains { $0.mark?.act != nil }       // it is busy already
                if place < words.count, !acts, !WallBuilder.quietWords.contains(words[place]) {
                    result.append(Span(text: words[place], row: number, letters: first..<(last + 1)))
                }
                first = last + 1
            }
        }
        return result
    }
}

// MARK: The big moment

enum Moments {
    /// Scenes from here on have the colours of the big moment.
    static let peakScene = 1000

    /// The section with posters that has the least drive. Nil if there is only one, because then the song would have no posters at all.
    static func gentlest(_ blocks: [WallBlock], _ drive: [Double]) -> Int? {
        var sums: [Int: (total: Double, lines: Int)] = [:]
        for index in blocks.indices where blocks[index].calm != nil {
            let old = sums[blocks[index].scene] ?? (total: 0, lines: 0)
            sums[blocks[index].scene] = (total: old.total + drive[index], lines: old.lines + 1)
        }
        guard sums.count >= 2 else { return nil }
        var best: Int?
        var least = Double.infinity
        // In order, so that a song always looks the same. Of equal ones the later wins: first verses should be strong.
        for scene in sums.keys.sorted() {
            guard let sum = sums[scene] else { continue }
            let average: Double = sum.total / Double(sum.lines)
            if average <= least {
                least = average
                best = scene
            }
        }
        return best
    }

    /// The one line of a song that gets everything: the start of the last chorus, or else the strongest line near the end.
    static func peak(_ blocks: [WallBlock], _ drive: [Double]) -> Int? {
        if let last = blocks.lastIndex(where: { $0.opensChorus && $0.airy == nil }) { return last }
        let sung = blocks.indices.filter { !blocks[$0].isBreak && blocks[$0].airy == nil }
        guard sung.count >= 6 else { return nil }
        return sung.suffix(sung.count * 2 / 5).max { drive[$0] < drive[$1] }
    }
}

extension WallPainter {
    // MARK: The cover

    /// Whether the biggest words of a line show the cover.
    func showsCover(_ block: WallBlock) -> Bool {
        guard film != nil, moving, !block.isPeak else { return false }
        return block.part == .chorus || (block.part == .plain && block.scene % 2 == 0)
    }

    /// Fills an outline with a slice of the cover that wanders slowly. Everything in the size of the outline, standing on the line.
    func develop(_ path: Path, width: Double, height: Double, _ edge: Color, _ opacity: Double, _ canvas: GraphicsContext) {
        guard let film, opacity > 0.01 else { return }
        let wide: Double = width * 1.08
        let tall: Double = wide / max(film.aspect, 0.2)
        let spare: Double = max(tall - height, 0)
        let y: Double = -height / 2 - tall / 2 + sin(time * 0.22) * spare * 0.36
        let x: Double = -width * 0.04 + sin(time * 0.17) * width * 0.03
        var shot = canvas
        shot.opacity = opacity * 0.94
        shot.clip(to: path)
        shot.draw(film.image, in: CGRect(x: x, y: y, width: wide, height: tall))
        // A fine edge keeps the letters readable where the cover is as dark as the wall.
        var rim = canvas
        rim.opacity = opacity
        rim.stroke(path, with: .color(edge), lineWidth: CGFloat(height * 0.018))
    }

    // MARK: Choruses that are remembered

    /// From the second chorus on, the lines of the earlier ones are still on the wall, and every new one joins them.
    func recall(_ canvas: GraphicsContext, _ index: Int, _ color: Color, _ strength: Double) {
        let known = min(blocks[index].recalls, memory.count)
        guard known > 0, strength > 0.02 else { return }
        let places: [Int] = [5, 8, 2, 10, 0, 6, 3, 11, 1, 7, 4, 9]
        let width = Double(size.width)
        let height = Double(size.height)
        let age: Double = time - blocks[index].start
        for number in max(known - places.count, 0)..<known {
            let row = memory[number]
            let place = places[number % places.count]
            let scale: Double = min(height * 0.052 / Double(row.box.height), width * 0.92 / Double(row.box.width))
            let long: Double = Double(row.box.width) * scale
            let way: Double = place % 2 == 0 ? 1 : -1
            let drift: Double = way * (time * 5).truncatingRemainder(dividingBy: 400) * 0.1
            let x: Double = place % 2 == 0 ? width * 0.03 + drift : width * 0.97 - long + drift
            let y: Double = height * (0.075 + 0.082 * Double(place))
            let isNew = number == known - 1
            var spot = canvas
            spot.opacity = strength * 0.17 * (isNew ? smooth(age / 0.9) : 1)
            spot.translateBy(x: CGFloat(x), y: CGFloat(y))
            spot.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
            spot.translateBy(x: -row.box.minX, y: -row.box.minY)
            spot.fill(row.path, with: .color(color))
        }
    }

    // MARK: Words that stay

    /// The word that both lines share glides from its old place to its new one, at the same pace as the camera.
    func glide(_ canvas: GraphicsContext, _ index: Int, _ part: Double) {
        guard index > 0, let carry = blocks[index].carry else { return }
        let old = blocks[index - 1]
        let new = blocks[index]
        let oldRow = old.rows[carry.fromRow]
        let newRow = new.rows[carry.row]
        let oldInk = palette.colors(cover, old.scene, old.mood, old.part).color(oldRow.ink, 0)
        let newInk = palette.colors(cover, new.scene, new.mood, new.part).color(newRow.ink, 0)
        func between(_ a: Double, _ b: Double) -> Double { a + (b - a) * part }
        for (here, there) in zip(carry.from, carry.letters) {
            let from = onWall(old, oldRow, oldRow.letters[here])
            let to = onWall(new, newRow, newRow.letters[there])
            let scale: Double = between(oldRow.scale, newRow.scale)
            var spot = canvas
            spot.translateBy(x: CGFloat(between(Double(from.x), Double(to.x))), y: CGFloat(between(Double(from.y), Double(to.y))))
            spot.rotate(by: .radians(between(old.angle, new.angle)))
            spot.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
            let path = newRow.letters[there].path
            spot.fill(path, with: .color(oldInk))
            spot.opacity = part
            spot.fill(path, with: .color(newInk))
        }
    }

    private func onWall(_ block: WallBlock, _ row: WallRow, _ letter: WallLetter) -> CGPoint {
        let x: Double = row.x + letter.x * row.scale
        let c: Double = cos(block.angle)
        let s: Double = sin(block.angle)
        return CGPoint(x: block.x + x * c - row.y * s, y: block.y + x * s + row.y * c)
    }

    // MARK: Held notes

    /// How much wider the last word has become, when the singer seems to hold it.
    func held(_ block: WallBlock, _ age: Double) -> Double {
        guard moving, block.hold > 1.6 else { return 1 }
        let since: Double = age - (block.times.last ?? 0) - 0.45
        return 1 + 0.15 * slowing(since / max(block.hold - 0.6, 0.5))
    }

    // MARK: The end

    /// Seconds since the last look at the song began. Nil before that, and when there is no room for one.
    var ending: Double? {
        guard moving, duration > 60, let last = blocks.last(where: { !$0.isBreak }) else { return nil }
        let start: Double = max(duration - 7, last.start + 3)
        guard duration - start >= 4, time > start else { return nil }
        return time - start
    }

    /// The colours drain away, then the title comes back small, like at the end of a film.
    func finish(_ canvas: GraphicsContext) {
        guard let age = ending else { return }
        let screen = Path(CGRect(x: -2, y: -2, width: size.width + 4, height: size.height + 4))
        var grey = canvas
        grey.blendMode = .saturation
        grey.opacity = smooth(age / 1.8)
        grey.fill(screen, with: .color(.gray))
        canvas.fill(screen, with: .color(.black.opacity(smooth((age - 1.2) / 1.8))))
        var y: Double = Double(size.height) * 0.5
        for (number, row) in credits.enumerated() {
            let shown: Double = smooth((age - 2.6 - Double(number) * 0.35) / 0.9)
            let most: Double = Double(size.height) * (number == 0 ? 0.052 : 0.02)
            let scale: Double = min(most / Double(row.box.height), Double(size.width) * 0.6 / Double(row.box.width))
            var spot = canvas
            spot.opacity = shown * (number == 0 ? 0.95 : 0.6)
            spot.translateBy(x: size.width / 2 - row.box.width * CGFloat(scale) / 2, y: CGFloat(y))
            spot.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
            spot.translateBy(x: -row.box.minX, y: -row.box.minY)
            spot.fill(row.path, with: .color(.white))
            y += Double(row.box.height) * scale + Double(size.height) * 0.032
        }
    }
}
