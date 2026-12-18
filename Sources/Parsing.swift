import Foundation

struct Track: Equatable {
    var title: String
    var artist: String
    var album: String
    var duration: Double
    var artworkURL: String
    var key: String { [title, artist, album].joined(separator: "|") }
}

struct PlayerSnapshot: Equatable {
    var isPlaying: Bool
    var position: Double
    var track: Track

    /// Reads the one-line answer of the player scripts. Times arrive in milliseconds.
    init?(scriptOutput: String) {
        let parts = scriptOutput
            .trimmingCharacters(in: .newlines)
            .components(separatedBy: "\u{1F}")
        guard parts.count >= 7, !parts[1].isEmpty else { return nil }
        isPlaying = parts[0] == "playing"
        position = (Double(parts[5]) ?? 0) / 1000
        track = Track(title: parts[1], artist: parts[2], album: parts[3],
                      duration: (Double(parts[4]) ?? 0) / 1000, artworkURL: parts[6])
    }
}

struct LyricLine: Equatable, Identifiable {
    var id: Int
    var time: Double
    var text: String
    /// When each word starts, in the few files that say so.
    var stamps: [Double] = []
    /// What stood in brackets in front of the text, for example who sings.
    var tag = ""
    /// 1 or 2 in a duet, otherwise 0.
    var singer = 0
}

enum LRC {
    /// Parses "[mm:ss.xx] text", including lines that carry several timestamps.
    static func parse(_ source: String) -> [LyricLine] {
        var found: [(Double, String, [Double], String)] = []
        for raw in source.components(separatedBy: .newlines) {
            var rest = Substring(raw.trimmingCharacters(in: .whitespaces))
            var times: [Double] = []
            var tag = ""
            while rest.hasPrefix("["), let end = rest.firstIndex(of: "]") {
                let stamp = rest[rest.index(after: rest.startIndex)..<end]
                let pieces = stamp.split(separator: ":")
                if pieces.count == 2, let m = Double(pieces[0]), let s = Double(pieces[1]) {
                    times.append(m * 60 + s)
                } else if !times.isEmpty, stamp.contains(where: { $0.isLetter }) {
                    tag = stamp.trimmingCharacters(in: CharacterSet(charactersIn: ": "))
                }
                rest = rest[rest.index(after: end)...]
            }
            let (text, stamps) = words(rest.trimmingCharacters(in: .whitespaces))
            // A line that is sung several times can only have the word times of one of them.
            for time in times { found.append((time, text, times.count == 1 ? stamps : [], tag)) }
        }
        return found
            .sorted { $0.0 < $1.0 }
            .enumerated()
            .map { LyricLine(id: $0.offset, time: $0.element.0, text: $0.element.1, stamps: $0.element.2, tag: $0.element.3) }
    }

    /// Some files time every word: "<00:12.30> Hello <00:12.80> there".
    private static func words(_ source: String) -> (String, [Double]) {
        guard source.contains("<"), source.contains(":") else { return (source, []) }
        var text: [String] = []
        var stamps: [Double] = []
        var latest: Double?
        var isComplete = true
        for piece in source.replacingOccurrences(of: "<", with: " <").replacingOccurrences(of: ">", with: "> ").split(separator: " ") {
            if piece.hasPrefix("<"), piece.hasSuffix(">") {
                let parts = piece.dropFirst().dropLast().split(separator: ":")
                if parts.count == 2, let m = Double(parts[0]), let s = Double(parts[1]) {
                    latest = m * 60 + s
                    continue
                }
            }
            text.append(String(piece))
            if let latest { stamps.append(latest) } else { isComplete = false }
        }
        return (text.joined(separator: " "), isComplete ? stamps : [])
    }

    static func index(in lines: [LyricLine], at time: Double) -> Int? {
        lines.lastIndex { $0.time <= time }
    }
}

func timeText(_ seconds: Double) -> String {
    guard seconds.isFinite else { return "0:00" }
    let total = max(0, Int(seconds))
    return String(format: "%d:%02d", total / 60, total % 60)
}

/// Runs a command off the main thread and returns what it printed, or nil on failure.
func runTool(_ path: String, _ arguments: [String]) async -> Data? {
    await withCheckedContinuation { (done: CheckedContinuation<Data?, Never>) in
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            let pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = arguments
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                done.resume(returning: process.terminationStatus == 0 ? data : nil)
            } catch {
                done.resume(returning: nil)
            }
        }
    }
}
