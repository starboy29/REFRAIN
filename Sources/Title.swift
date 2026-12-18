import SwiftUI

// The start of a song: its title fills the screen in big stretched rows, which push each other around with the sound.

struct TitleRow {
    var path: Path
    var box: CGRect
}

enum TitleSplitter {
    private static let small: Set<String> = ["a", "an", "the", "in", "on", "of", "to", "for", "and", "or", "my", "your", "i", "is", "at", "it", "me", "we", "&", "de", "la", "el"]
    private static let extras = ["remaster", "live", "mix", "edit", "version", "acoustic", "single", "radio", "bonus", "demo", "mono", "stereo", "instrumental", "from "]

    /// "Queen - Under Pressure (Remastered 2011)" becomes "Under Pressure".
    static func name(title: String, artist: String) -> String {
        var name = TitleCleaner.clean(title: title, artist: artist, split: false).title
        if let dash = name.range(of: #"\s+[-–—]\s+"#, options: .regularExpression) {
            let left = String(name[..<dash.lowerBound])
            let right = String(name[dash.upperBound...])
            let isArtist = !artist.isEmpty && (artist.localizedCaseInsensitiveContains(left) || left.localizedCaseInsensitiveContains(artist))
            let isExtra = extras.contains { right.lowercased().contains($0) }
            if isArtist { name = right } else if isExtra { name = left }
        }
        return name.trimmingCharacters(in: .whitespaces)
    }

    /// Two to four short lines. Small words stay with the word after them.
    static func lines(_ name: String) -> [String] {
        var groups: [String] = []
        var waiting: [String] = []
        for word in name.split(whereSeparator: { $0.isWhitespace }).map(String.init) {
            waiting.append(word)
            if !small.contains(word.lowercased()) {
                groups.append(waiting.joined(separator: " "))
                waiting = []
            }
        }
        if !waiting.isEmpty {
            let rest = waiting.joined(separator: " ")
            if groups.isEmpty { groups = [rest] } else { groups[groups.count - 1] += " " + rest }
        }
        while groups.count > 4 {
            // The two neighbours that are shortest together become one line.
            var at: Int = 0
            var shortest: Int = Int.max
            for i in 0..<(groups.count - 1) {
                let a: Int = groups[i].count
                let b: Int = groups[i + 1].count
                let total: Int = a + b
                if total < shortest {
                    shortest = total
                    at = i
                }
            }
            let second: String = groups.remove(at: at + 1)
            groups[at] += " " + second
        }
        return groups
    }
}

extension WallPainter {
    /// When the title gives way to the bars or to the first line. Nil in every part but the start of a song.
    func titleEnd(_ index: Int) -> Double? {
        guard moving, index == 0, !title.isEmpty, blocks[0].isBreak else { return nil }
        let longest: Double = 20
        guard blocks.count > 1 else { return longest }
        let sung = blocks[1].start
        // The bars only take over if there is enough time left for them.
        return sung - longest < 5 ? sung : longest
    }

    func showTitle(_ canvas: GraphicsContext, _ index: Int, until end: Double) {
        let block = blocks[index]
        let colors = palette.colors(cover, block.scene, block.mood, block.part)
        let width = Double(size.width)
        let height = Double(size.height)
        let age: Double = time - block.start
        let isLast = blocks.count > 1 && blocks[1].start == end
        // The curtain closes over the rows. Otherwise they leave before something else comes.
        let leaves: Double = isLast && passage(1) == .curtain ? end + 10 : end - 0.85

        var rows = title
        while rows.count < 4 { rows += title }
        let bright = (count.count / 4) % rows.count

        // Every row listens to its own part of the sound. A loud one grows and squeezes the others.
        var weights: [Double] = []
        for number in rows.indices {
            let place: Double = 0.05 + 0.6 * Double(number) / Double(rows.count)
            let kick: Double = number == bright ? 1.1 * force * count.punch : 0
            weights.append(0.8 + 1.1 * loudness(place) * (1 - 0.8 * count.tension) + kick)
        }
        let total: Double = weights.reduce(0, +)
        let gap: Double = height * 0.014
        let top: Double = height * 0.265
        let room: Double = height * 0.665 - gap * Double(rows.count - 1)
        let wide: Double = width * 0.88
        var y = top
        for (number, row) in rows.enumerated() {
            let tall: Double = room * weights[number] / total
            let way: Double = number % 2 == 0 ? -1 : 1
            let come: Double = slowing((age - Double(number) * 0.09) / 0.55)
            let go: Double = smooth((time - leaves - Double(number) * 0.05) / 0.4)
            let shift: Double = ((1 - come) * way - go * way) * width * 1.05
            var spot = canvas
            spot.translateBy(x: CGFloat((width - wide) / 2 + shift), y: CGFloat(y))
            spot.scaleBy(x: CGFloat(wide) / row.box.width, y: CGFloat(tall) / row.box.height)
            spot.translateBy(x: -row.box.minX, y: -row.box.minY)
            if come > 0, go < 1 {
                spot.fill(row.path, with: .color(number == bright ? colors.accent : colors.middle))
                if number != bright { window(row, spot, y: y, tall: tall, wide: wide, smooth((age - 0.5) / 0.9)) }
            }
            y += tall + gap
        }
    }

    /// The rows are windows in front of one big cover.
    private func window(_ row: TitleRow, _ canvas: GraphicsContext, y: Double, tall: Double, wide: Double, _ opacity: Double) {
        guard let film, opacity > 0.01 else { return }
        // The cover keeps its shape, although the row is stretched, so its place is worked out backwards.
        let scaleX: Double = wide / Double(row.box.width)
        let scaleY: Double = tall / Double(row.box.height)
        let high: Double = wide / max(film.aspect, 0.2)
        let middle: Double = Double(size.height) * 0.6 + sin(time * 0.3) * Double(size.height) * 0.04
        let place = CGRect(x: Double(row.box.minX), y: Double(row.box.minY) + (middle - high / 2 - y) / scaleY,
                           width: wide / scaleX, height: high / scaleY)
        var shot = canvas
        shot.opacity = opacity * 0.9
        shot.clip(to: row.path)
        shot.draw(film.image, in: place)
    }
}
