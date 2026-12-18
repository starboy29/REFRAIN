import Foundation

// How a song is built: which lines are the chorus, and when the drums leave and come back.

enum SongPart {
    /// No chorus was found, so nothing is held back.
    case plain
    case verse, chorus

    /// Size of the words.
    var room: Double {
        switch self {
        case .plain: return 1
        case .verse: return 0.88
        case .chorus: return 1.13
        }
    }
    /// How hard drums hit.
    var force: Double {
        switch self {
        case .plain: return 1
        case .verse: return 0.8
        case .chorus: return 1.3
        }
    }
    /// How long the camera takes to the next line.
    var travel: Double {
        switch self {
        case .plain: return 1
        case .verse: return 1.15
        case .chorus: return 0.7
        }
    }
}

enum ChorusFinder {
    /// A chorus is where several lines in a row come back later in the song. An empty line is a part without singing.
    static func parts(_ lines: [[String]]) -> [SongPart] {
        let plain = [SongPart](repeating: .plain, count: lines.count)
        let sung: [Int] = lines.indices.filter { !lines[$0].isEmpty }
        guard sung.count >= 8, sung.count <= 400 else { return plain }
        let words: [Set<String>] = sung.map { Set(lines[$0]) }

        func isSame(_ a: Int, _ b: Int) -> Bool {
            let both = words[a].intersection(words[b]).count
            let all = words[a].count + words[b].count - both
            return all > 0 && Double(both) / Double(all) >= 0.7
        }
        // How often each line comes back together with the line after it.
        var returns = [Int](repeating: 0, count: sung.count)
        // One line in between may be sung differently.
        for step in 1...2 {
            for first in 0..<(sung.count - step) {
                var found = 0
                for other in 0..<(sung.count - step) where abs(other - first) >= 3 {
                    if isSame(first, other), isSame(first + step, other + step) { found += 1 }
                }
                for line in first...(first + step) { returns[line] = max(returns[line], found) }
            }
        }
        // When most of the song repeats, only the part that repeats most is the chorus.
        for least in 1...6 {
            var isChorus = returns.map { $0 >= least }
            for index in isChorus.indices.dropFirst().dropLast() where !isChorus[index] {
                if isChorus[index - 1], isChorus[index + 1] { isChorus[index] = true }
            }
            let share = Double(isChorus.filter { $0 }.count) / Double(sung.count)
            if share == 0 { return plain }
            if share > 0.65 { continue }
            var result = plain
            for (index, line) in sung.enumerated() { result[line] = isChorus[index] ? .chorus : .verse }
            // A part without singing goes with the line before it.
            var last = SongPart.verse
            for line in result.indices {
                if lines[line].isEmpty { result[line] = last } else { last = result[line] }
            }
            return result
        }
        return plain
    }
}

/// Follows the drums. When they stop after playing steadily, tension builds up. The next hit lets it go: the drop.
struct DropWatch {
    private(set) var tension: Double = 0
    private(set) var sinceDrop: Double = 100
    private(set) var dropPower: Double = 0
    private(set) var drops = 0
    /// A clock for the background, which nearly stops while tension is high and races after a drop.
    private(set) var flow: Double = 0
    private var steadyKicks = 0
    private var quiet: Double = 0
    private var usualGap: Double = 0.6

    mutating func step(_ passed: Double, isKick: Bool) {
        sinceDrop += passed
        quiet += passed
        if isKick {
            if tension > 0.3 {
                dropPower = min(0.5 + 0.5 * tension, 1)
                sinceDrop = 0
                drops = (drops + 1) % 1000
                steadyKicks = 0
            }
            if quiet < 1.5 {
                steadyKicks += 1
                usualGap += (quiet - usualGap) * 0.2
            } else {
                steadyKicks = 1
            }
            quiet = 0
        }
        // Only drums that played steadily can be missed.
        let patience: Double = max(1.5, usualGap * 3.5)
        // After a while it isn't a build-up any more, just a quiet part, so most of the tension goes again.
        let most: Double = quiet > patience + 10 ? 0.4 : 1
        let wanted: Double = steadyKicks >= 8 ? min(max((quiet - patience) / 2.2, 0), most) : 0
        let ease: Double = wanted > tension ? 0.25 : (isKick || quiet < 1 ? 0.06 : 1.5)
        tension += (wanted - tension) * (1 - exp(-passed / ease))
        let race: Double = 4 * dropPower * exp(-sinceDrop / 0.5)
        flow += passed * (1 - 0.92 * tension + race)
    }

    mutating func forget() {
        let clock = flow
        self = DropWatch()
        flow = clock
    }

    /// Full just after a drop, and gone a second later.
    var blast: Double {
        guard sinceDrop < 1.6 else { return 0 }
        return dropPower * exp(-sinceDrop * 4.5) * (1 - exp(-sinceDrop * 45))
    }
}
