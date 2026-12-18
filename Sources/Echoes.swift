import AppKit
import SwiftUI

// Background vocals. Lyric files put them in brackets: "I'm on my way (on my way)". In the Words look they
// aren't written among the other words, but fill the wall behind them in big faint rows, like an echo.

struct WallEcho {
    struct Part {
        var path: Path
        var width: Double
    }
    /// The phrase, cut into pieces of a few words. Rows take turns showing them.
    var parts: [Part]
    var height: Double
    var start: Double
    var end: Double
}

enum EchoReader {
    /// Takes the bracketed words out of the lines.
    static func split(_ lyrics: [LyricLine]) -> (lines: [LyricLine], echoes: [LyricLine]) {
        var lines: [LyricLine] = []
        var echoes: [LyricLine] = []
        var isInside = false
        for (index, line) in lyrics.enumerated() {
            let next: LyricLine? = index + 1 < lyrics.count ? lyrics[index + 1] : nil
            let found = read(line.text, &isInside)
            // A bracket may run on into the next line, but only if it is closed there. Otherwise someone forgot to close it.
            if isInside, !closesFirst(next?.text ?? "") { isInside = false }
            if found.echoes.isEmpty {
                lines.append(line)
                continue
            }
            let sung = wordCount(found.main) + found.echoes.reduce(0) { $0 + wordCount($1.text) }
            let long: Double = max((next?.time ?? line.time + 5) - line.time, 0.5)
            let perWord: Double = min(0.34, long * 0.62 / Double(max(sung, 1)))
            for echo in found.echoes {
                echoes.append(LyricLine(id: echoes.count, time: line.time + Double(echo.before) * perWord, text: echo.text))
            }
            if hasWords(found.main) { lines.append(LyricLine(id: line.id, time: line.time, text: found.main, singer: line.singer)) }
        }
        // Some files put nearly everything in brackets. Then they mean nothing.
        let sungLines = lines.filter { hasWords($0.text) }.count
        if sungLines * 4 < echoes.count { return (lyrics, []) }
        return (lines, echoes)
    }

    private static func hasWords(_ text: String) -> Bool { text.contains { $0.isLetter || $0.isNumber } }
    private static func wordCount(_ text: String) -> Int { text.split(whereSeparator: { $0.isWhitespace }).count }
    private static func closesFirst(_ text: String) -> Bool {
        guard let bracket = text.first(where: { "()（）".contains($0) }) else { return false }
        return ")）".contains(bracket)
    }

    private static func read(_ text: String, _ isInside: inout Bool) -> (main: String, echoes: [(text: String, before: Int)]) {
        var main = ""
        var echo = ""
        var echoes: [(text: String, before: Int)] = []
        var before = 0
        func finish() {
            let clean = echo.trimmingCharacters(in: .whitespaces)
            echo = ""
            guard hasWords(clean) else { return }
            let earlier = echoes.reduce(0) { $0 + wordCount($1.text) }
            echoes.append((text: clean, before: before + earlier))
        }
        before = wordCount(main)
        for letter in text {
            if "(（".contains(letter) {
                if isInside { continue }
                isInside = true
                before = wordCount(main)
                main += " "
            } else if ")）".contains(letter) {
                if isInside { finish() }
                isInside = false
            } else if isInside {
                echo.append(letter)
            } else {
                main.append(letter)
            }
        }
        if isInside { finish() }
        main = main.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        for mark in [",", ".", "!", "?"] { main = main.replacingOccurrences(of: " " + mark, with: mark) }
        return (main, echoes)
    }

    /// Short pieces, so that the letters can be big.
    static func pieces(_ text: String) -> [String] {
        var result: [String] = []
        var piece = ""
        for word in text.split(whereSeparator: { $0.isWhitespace }) {
            if !piece.isEmpty, piece.count + word.count + 1 > 16 {
                result.append(piece)
                piece = ""
            }
            piece += piece.isEmpty ? String(word) : " " + String(word)
        }
        if !piece.isEmpty { result.append(piece) }
        return result
    }
}

/// Paints the phrase that is being sung in the background.
struct EchoPainter {
    let size: CGSize
    let time: Double
    let moving: Bool
    /// How far a kick has swollen the rows, from 0.
    let swell: Double
    let color: Color
    /// When nobody sings in front, the rows may be clearer.
    let isAlone: Bool

    static func isShowing(_ echoes: [WallEcho], at time: Double) -> Bool {
        guard let echo = echoes.last(where: { $0.start <= time }) else { return false }
        return time < echo.end + 0.25
    }

    func paint(_ echoes: [WallEcho], _ canvas: GraphicsContext) {
        guard let echo = echoes.last(where: { $0.start <= time }), time < echo.end + 0.25, !echo.parts.isEmpty else { return }
        let width = Double(size.width)
        let height = Double(size.height)
        let widest: Double = echo.parts.map(\.width).max() ?? 1
        let scale: Double = min(height * 0.15 / echo.height, width * 0.85 / max(widest, 1))
        let spacing: Double = echo.height * scale * 1.42
        let rows: Int = min(Int(height * 1.25 / spacing) + 1, 15)
        let middle: Double = Double(rows - 1) / 2
        let age: Double = moving ? time - echo.start : 100
        let leaving: Double = min(max((time - echo.end) / 0.25, 0), 1)

        var wall = canvas
        wall.translateBy(x: size.width / 2, y: size.height / 2)
        wall.rotate(by: .degrees(-5))
        wall.scaleBy(x: CGFloat(1 + swell), y: CGFloat(1 + swell))

        for row in 0..<rows {
            let away: Double = abs(Double(row) - middle)
            let wait: Double = away * 0.06                     // it spreads outwards from the middle
            let left: Double = 1 - min(max((age - wait) / 0.4, 0), 1)
            let shown: Double = 1 - left * left * left
            guard shown > 0.01 else { continue }
            // Fainter in the middle, where the other words are.
            let edge: Double = min(away * spacing / (height * 0.42), 1)
            let strength: Double = isAlone ? 0.6 + 0.25 * edge : 0.34 + 0.4 * edge

            let part = echo.parts[row % echo.parts.count]
            let step: Double = (part.width + 60) * scale
            let way: Double = row % 2 == 0 ? 1 : -1
            let drift: Double = moving ? way * (age * 24 - (1 - shown) * width * 0.3) : 0
            let first: Double = drift.truncatingRemainder(dividingBy: step) + (row % 2 == 0 ? 0 : step / 2)
            let copies: Int = min(Int(width * 0.62 / step) + 2, 12)
            var line = wall
            line.opacity = strength * shown * (1 - leaving)
            line.translateBy(x: 0, y: CGFloat((Double(row) - middle) * spacing + echo.height * scale / 2))
            for copy in -copies...copies {
                let x: Double = first + Double(copy) * step - part.width * scale / 2
                if x > width * 0.65 || x + part.width * scale < -width * 0.65 { continue }
                var spot = line
                spot.translateBy(x: CGFloat(x), y: 0)
                spot.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
                spot.fill(part.path, with: .color(color))
            }
        }
    }
}
