import AppKit
import Combine
import SwiftUI

enum Player: String, CaseIterable {
    case spotify = "com.spotify.client"
    case music = "com.apple.Music"

    var name: String { self == .spotify ? "Spotify" : "Music" }
    var changeNotice: String {
        self == .spotify ? "com.spotify.client.PlaybackStateChanged" : "com.apple.Music.playerInfo"
    }
    @MainActor var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: rawValue).isEmpty
    }

    var stateScript: String {
        let scale = self == .spotify ? "1" : "1000"   // Spotify reports milliseconds already
        let art = self == .spotify ? "artwork url of t" : "\"\""
        return """
        set sep to character id 31
        tell application id "\(rawValue)"
            if player state is stopped then return "stopped"
            set t to current track
            set s to "paused"
            if player state is playing then set s to "playing"
            set d to ((duration of t) * \(scale)) as integer
            set p to ((player position) * 1000) as integer
            return s & sep & (name of t) & sep & (artist of t) & sep & (album of t) & sep & d & sep & p & sep & \(art)
        end tell
        """
    }
}

/// Where the current track comes from: a music app we can script, or anything else macOS reports.
struct MusicSource: Equatable {
    var bundle: String
    var name: String
    var player: Player?
}

@MainActor
final class MusicModel: ObservableObject {
    @Published private(set) var track: Track?
    @Published private(set) var isPlaying = false
    @Published private(set) var artwork: NSImage?
    @Published private(set) var accent = Color.white
    /// The real main colours of the cover, most common first. Empty until it has loaded.
    @Published private(set) var coverInks: [Ink] = []
    /// Four colours taken from the corners of the cover.
    @Published private(set) var palette = MusicModel.plainPalette
    /// Nil when the player can't report it, as with browsers.
    @Published private(set) var volume: Double?
    @Published private(set) var shuffling: Bool?
    @Published private(set) var lyrics: [LyricLine] = []
    @Published private(set) var source: MusicSource?
    @Published private(set) var needsPermission = false

    /// Where the pointer is while the progress bar is being dragged.
    @Published var scrubTarget: Double?

    nonisolated static let plainPalette = [Color.white.opacity(0.5), Color.gray.opacity(0.5)]
    private let settings: Prefs
    private var anchor = Date()
    private var anchorPosition: Double = 0
    private var refreshing = false
    private var refreshAgain = false
    private var bag = Set<AnyCancellable>()

    init(settings: Prefs) {
        self.settings = settings
        let center = DistributedNotificationCenter.default()
        for player in Player.allCases {
            center.publisher(for: Notification.Name(player.changeNotice))
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.refresh() }
                .store(in: &bag)
        }
        Timer.publish(every: 4, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &bag)
        refresh()
    }

    func position(at date: Date = Date()) -> Double {
        let moved = isPlaying ? date.timeIntervalSince(anchor) : 0
        let length = track?.duration ?? 0   // live streams have none
        return min(max(anchorPosition + moved, 0), length > 0 ? length : .infinity)
    }

    // MARK: Reading the player

    func refresh() {
        if refreshing { refreshAgain = true; return }
        refreshing = true
        Task {
            await readPlayers()
            refreshing = false
            if refreshAgain { refreshAgain = false; refresh() }
        }
    }

    private func readPlayers() async {
        var best: (MusicSource, PlayerSnapshot)?
        var refused = false
        // Only asks apps that are already open, because a script would launch them.
        for candidate in Player.allCases where candidate.isRunning {
            guard let data = await runTool("/usr/bin/osascript", ["-e", candidate.stateScript]) else {
                refused = true
                continue
            }
            guard let snapshot = PlayerSnapshot(scriptOutput: String(decoding: data, as: UTF8.self)) else { continue }
            if best == nil || (snapshot.isPlaying && best?.1.isPlaying == false) {
                best = (MusicSource(bundle: candidate.rawValue, name: candidate.name, player: candidate), snapshot)
            }
        }
        // Browsers and other apps, whenever no music app is playing.
        if best?.1.isPlaying != true, let other = await SystemPlayer.read(), other.snapshot.isPlaying || best == nil {
            best = (MusicSource(bundle: other.bundle, name: other.name, player: nil), other.snapshot)
        }
        needsPermission = refused && best == nil
        guard let (newSource, snapshot) = best else {
            source = nil; track = nil; isPlaying = false; artwork = nil; lyrics = []
            return
        }
        let changed = snapshot.track.key != track?.key || newSource != source
        source = newSource
        track = snapshot.track
        isPlaying = snapshot.isPlaying
        anchor = Date()
        anchorPosition = snapshot.position
        if changed {
            artwork = nil
            accent = .white
            palette = Self.plainPalette
            coverInks = []
            volume = nil
            shuffling = nil
            loadPlayerOptions()
            lyrics = []
            let current = snapshot.track
            Task { await loadArtwork(for: current, from: newSource) }
            Task { await loadLyrics(for: current) }
        }
    }

    // MARK: Controls

    func playPause() { send("playpause", system: 2) }
    func next() { send("next track", system: 4) }
    func previous() { send("previous track", system: 5) }

    func seek(to seconds: Double) {
        anchor = Date()
        anchorPosition = seconds
        objectWillChange.send()
        settings.tap()
        guard let player = source?.player else {
            Task { await SystemPlayer.seek(to: seconds) }
            return
        }
        let target = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), seconds)
        Task { await tell(player, "set player position to \(target)") }
    }

    private func send(_ command: String, system: Int) {
        guard let source else { return }
        settings.tap()
        Task {
            if let player = source.player {
                await tell(player, command)
            } else {
                await SystemPlayer.send(system)
                try? await Task.sleep(nanoseconds: 300_000_000)   // browsers report the change a moment later
            }
            refresh()
        }
    }

    private func tell(_ player: Player, _ command: String) async {
        _ = await runTool("/usr/bin/osascript", ["-e", "tell application id \"\(player.rawValue)\" to \(command)"])
    }

    // MARK: Volume and shuffle

    func loadPlayerOptions() {
        guard let player = source?.player else { return }
        let shuffle = player == .spotify ? "shuffling" : "shuffle enabled"
        let script = "tell application id \"\(player.rawValue)\" to return (sound volume as text) & \" \" & (\(shuffle) as text)"
        Task {
            guard let data = await runTool("/usr/bin/osascript", ["-e", script]), source?.player == player else { return }
            let parts = String(decoding: data, as: UTF8.self).split(whereSeparator: \.isWhitespace)
            guard parts.count == 2, let level = Double(parts[0]) else { return }
            volume = min(max(level / 100, 0), 1)
            shuffling = parts[1] == "true"
        }
    }

    /// The bar follows the pointer, and the player hears about it once you let go.
    func setVolume(_ value: Double, finished: Bool) {
        volume = value
        guard finished, let player = source?.player else { return }
        Task { await tell(player, "set sound volume to \(Int((value * 100).rounded()))") }
    }

    func toggleShuffle() {
        guard let player = source?.player, let shuffling else { return }
        self.shuffling = !shuffling
        let name = player == .spotify ? "shuffling" : "shuffle enabled"
        Task { await tell(player, "set \(name) to \(!shuffling)") }
    }

    func openPlayer() {
        let id = source?.bundle ?? Player.spotify.rawValue
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: Artwork and lyrics

    private func loadArtwork(for track: Track, from source: MusicSource) async {
        var data: Data?
        if let url = URL(string: track.artworkURL), url.scheme == "https" {
            data = try? await URLSession.shared.data(from: url).0
        } else if source.player == nil {
            data = await SystemPlayer.artwork()
        } else if source.player == .music {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("perch-\(UUID().uuidString)")
            let script = """
            tell application id "com.apple.Music" to set d to raw data of artwork 1 of current track
            set f to open for access POSIX file "\(file.path)" with write permission
            write d to f
            close access f
            """
            _ = await runTool("/usr/bin/osascript", ["-e", script])
            data = try? Data(contentsOf: file)
            try? FileManager.default.removeItem(at: file)
        }
        if let found = data, found.count > 10_000_000 { data = nil }     // no cover is that big
        guard self.track?.key == track.key, let data, let image = NSImage(data: data) else { return }
        artwork = image
        accent = image.accentColor
        palette = image.cornerColors
        // Not hashValue, which is different every time the app starts.
        let seed = track.title.unicodeScalars.reduce(7) { ($0 * 31 + Int($1.value)) % 9973 }
        coverInks = image.mainInks.vivid(seed: seed)
    }

    func lyricsSettingChanged() {
        lyrics = []
        if let track { Task { await loadLyrics(for: track) } }
    }

    private struct LyricsAnswer: Decodable {
        var syncedLyrics: String?
        var duration: Double?
    }

    private func loadLyrics(for track: Track) async {
        guard settings.lyrics else { return }
        let fromBrowser = source.map { Player(rawValue: $0.bundle) == nil } ?? false
        let song = fromBrowser ? TitleCleaner.clean(title: track.title, artist: track.artist, split: true)
                               : (title: track.title, artist: track.artist)
        let names = [URLQueryItem(name: "track_name", value: song.title),
                     URLQueryItem(name: "artist_name", value: song.artist)]
        let exact = names + [URLQueryItem(name: "album_name", value: track.album),
                             URLQueryItem(name: "duration", value: String(Int(track.duration.rounded())))]
        var text: String?
        if !fromBrowser, let data = await fetchLyrics("get", exact) {
            text = (try? JSONDecoder().decode(LyricsAnswer.self, from: data))?.syncedLyrics
        }
        if text == nil, let data = await fetchLyrics("search", names) {
            let answers = (try? JSONDecoder().decode([LyricsAnswer].self, from: data)) ?? []
            text = Self.best(of: answers, length: track.duration)
        }
        // The dash may belong to the song name, so try again without splitting there.
        if text == nil, fromBrowser,
           case let whole = TitleCleaner.clean(title: track.title, artist: track.artist, split: false),
           let data = await fetchLyrics("search", [URLQueryItem(name: "track_name", value: whole.title),
                                                   URLQueryItem(name: "artist_name", value: whole.artist)]) {
            let answers = (try? JSONDecoder().decode([LyricsAnswer].self, from: data)) ?? []
            text = Self.best(of: answers, length: track.duration)
        }
        guard settings.lyrics, self.track?.key == track.key, let text else { return }
        lyrics = LRC.parse(text)
    }

    /// The version whose length is closest, so that the lines stay in time.
    private static func best(of answers: [LyricsAnswer], length: Double) -> String? {
        let synced = answers.filter { !($0.syncedLyrics ?? "").isEmpty }
        guard length > 0 else { return synced.first?.syncedLyrics }
        let closest = synced.min { abs(($0.duration ?? 0) - length) < abs(($1.duration ?? 0) - length) }
        guard let closest, abs((closest.duration ?? 0) - length) < 25 else { return nil }
        return closest.syncedLyrics
    }

    private func fetchLyrics(_ endpoint: String, _ query: [URLQueryItem]) async -> Data? {
        var parts = URLComponents(string: "https://lrclib.net/api/\(endpoint)")
        parts?.queryItems = query
        guard let url = parts?.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.setValue("Refrain (https://github.com/starboy29/Refrain)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data.count < 2_000_000 ? data : nil
    }
}

extension NSImage {
    /// The picture shrunk to side × side pixels, so that each pixel is an average of its area.
    private func averages(side: Int) -> [NSColor] {
        guard let image = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return [] }
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return [] }
        return (0..<side * side).map { index in
            NSColor(srgbRed: CGFloat(pixels[index * 4]) / 255, green: CGFloat(pixels[index * 4 + 1]) / 255,
                    blue: CGFloat(pixels[index * 4 + 2]) / 255, alpha: 1)
        }
    }

    /// Brightened, so that it stays readable on black.
    private static func lifted(_ color: NSColor) -> Color {
        Color(hue: Double(color.hueComponent), saturation: Double(min(color.saturationComponent * 1.3, 0.75)),
              brightness: Double(max(color.brightnessComponent, 0.85)))
    }

    var mainInks: [Ink] {
        Ink.main(of: averages(side: 28).map {
            Ink(red: Double($0.redComponent), green: Double($0.greenComponent), blue: Double($0.blueComponent))
        })
    }

    var accentColor: Color { averages(side: 1).first.map(Self.lifted) ?? .white }

    /// Clockwise from the bottom right, which is the order an angular gradient uses.
    var cornerColors: [Color] {
        let four = averages(side: 2)
        guard four.count == 4 else { return MusicModel.plainPalette }
        return [four[3], four[2], four[0], four[1]].map(Self.lifted)
    }
}
