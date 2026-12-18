import AppKit
import Combine

// MARK: Weather (Open-Meteo, no account needed)

struct Weather: Equatable {
    var degrees: Int
    var symbol: String
    var summary: String
}

@MainActor
final class WeatherModel: ObservableObject {
    @Published private(set) var now: Weather?
    private let settings: Prefs
    private var place: (city: String, latitude: Double, longitude: Double)?
    private var bag = Set<AnyCancellable>()

    private struct Places: Decodable {
        struct Place: Decodable { var latitude: Double; var longitude: Double }
        var results: [Place]?
    }
    private struct Forecast: Decodable {
        struct Current: Decodable { var temperature_2m: Double; var weather_code: Int; var is_day: Int }
        var current: Current
    }

    init(settings: Prefs) {
        self.settings = settings
        Timer.publish(every: 1800, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &bag)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .delay(for: .seconds(10), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &bag)
        refresh()
    }

    func refresh() {
        let city = settings.city
        guard settings.weather, !city.isEmpty else { now = nil; return }
        Task { await load(city) }
    }

    private func load(_ city: String) async {
        if place?.city != city {
            now = nil
            guard let found: Places = await fetch("https://geocoding-api.open-meteo.com/v1/search",
                                                  ["name": city, "count": "1"]),
                  let first = found.results?.first else { return }
            place = (city, first.latitude, first.longitude)
        }
        guard let place, place.city == settings.city,
              let forecast: Forecast = await fetch("https://api.open-meteo.com/v1/forecast",
                                                   ["latitude": String(place.latitude),
                                                    "longitude": String(place.longitude),
                                                    "current": "temperature_2m,weather_code,is_day"]),
              settings.weather, settings.city == city else { return }
        let (symbol, summary) = Self.describe(forecast.current.weather_code, day: forecast.current.is_day == 1)
        now = Weather(degrees: Int(forecast.current.temperature_2m.rounded()), symbol: symbol, summary: summary)
    }

    private func fetch<T: Decodable>(_ address: String, _ query: [String: String]) async -> T? {
        var parts = URLComponents(string: address)
        parts?.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = parts?.url, let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func describe(_ code: Int, day: Bool) -> (String, String) {
        switch code {
        case 0, 1: return (day ? "sun.max.fill" : "moon.stars.fill", "Clear")
        case 2: return (day ? "cloud.sun.fill" : "cloud.moon.fill", "Partly cloudy")
        case 3: return ("cloud.fill", "Cloudy")
        case 45, 48: return ("cloud.fog.fill", "Fog")
        case 51...57: return ("cloud.drizzle.fill", "Drizzle")
        case 61...67, 80...82: return ("cloud.rain.fill", "Rain")
        case 71...77, 85, 86: return ("cloud.snow.fill", "Snow")
        case 95...99: return ("cloud.bolt.rain.fill", "Thunderstorm")
        default: return ("cloud.fill", "Cloudy")
        }
    }
}

// MARK: Focus

@MainActor
final class FocusModel: ObservableObject {
    /// Name of the active Focus. Stays nil without Full Disk Access, because macOS hides the file.
    @Published private(set) var name: String?
    private var bag = Set<AnyCancellable>()
    private let folder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/DoNotDisturb/DB")

    init() {
        read()
        Timer.publish(every: 3, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.read() }
            .store(in: &bag)
    }

    private func firstEntry(_ file: String) -> [String: Any]? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(file)),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return (root["data"] as? [[String: Any]])?.first
    }

    private func read() {
        var active: String?
        if let records = firstEntry("Assertions.json")?["storeAssertionRecords"] as? [[String: Any]],
           let details = records.last?["assertionDetails"] as? [String: Any],
           let id = details["assertionDetailsModeIdentifier"] as? String {
            let modes = firstEntry("ModeConfigurations.json")?["modeConfigurations"] as? [String: Any]
            let mode = (modes?[id] as? [String: Any])?["mode"] as? [String: Any]
            active = mode?["name"] as? String ?? "Focus"
        }
        if active != name { name = active }
    }
}

// MARK: Coding assistants

struct AgentSession: Identifiable, Equatable, Sendable {
    enum Status: Equatable, Sendable { case working, waiting, done }
    var id: String      // path of the session file
    var tool: String
    var project: String
    var status: Status
    var changed: Date
}

/// Reads the newest lines of the session logs that Claude Code and Codex keep on this Mac. Read only.
enum AgentScanner {
    static func scan(now: Date = Date()) -> [AgentSession] {
        let files = FileManager.default
        let home = files.homeDirectoryForCurrentUser
        var found: [(URL, Date, Bool)] = []

        func collect(_ folder: URL, isClaude: Bool) {
            let entries = (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            for file in entries where file.pathExtension == "jsonl" {
                let changed = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                if let changed, now.timeIntervalSince(changed) < 1800 { found.append((file, changed, isClaude)) }
            }
        }
        func folders(_ parent: URL) -> [URL] {
            (try? files.contentsOfDirectory(at: parent, includingPropertiesForKeys: nil)) ?? []
        }

        let roots = [home.appendingPathComponent(".claude")] + folders(home.appendingPathComponent(".claude-profiles"))
        for root in roots {
            for project in folders(root.appendingPathComponent("projects")) { collect(project, isClaude: true) }
        }
        for daysAgo in 0..<3 {
            let day = Calendar.current.dateComponents([.year, .month, .day], from: now.addingTimeInterval(Double(-daysAgo) * 86400))
            let path = String(format: ".codex/sessions/%04d/%02d/%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
            collect(home.appendingPathComponent(path), isClaude: false)
        }

        return found
            .sorted { $0.1 > $1.1 }
            .prefix(6)
            .compactMap { session($0.0, changed: $0.1, isClaude: $0.2, now: now) }
    }

    private static func session(_ file: URL, changed: Date, isClaude: Bool, now: Date) -> AgentSession? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        let head = (try? handle.read(upToCount: 16_384)) ?? Data()
        let length = (try? handle.seekToEnd()) ?? 0
        let tailStart = length > 131_072 ? length - 131_072 : 0
        try? handle.seek(toOffset: tailStart)
        let tail = (try? handle.readToEnd()) ?? Data()

        let quiet = now.timeIntervalSince(changed)
        let lines = objects(in: tail)
        let status = isClaude ? claudeStatus(lines, quiet: quiet) : codexStatus(lines, quiet: quiet)
        let folder = isClaude ? (lines.last(where: { $0["cwd"] != nil })?["cwd"] as? String) : codexFolder(head)
        let project = folder.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "Session"
        return AgentSession(id: file.path, tool: isClaude ? "Claude Code" : "Codex", project: project,
                            status: status, changed: changed)
    }

    /// Lines cut off at either end simply fail to parse and are skipped.
    private static func objects(in data: Data) -> [[String: Any]] {
        data.split(separator: 10).compactMap { (try? JSONSerialization.jsonObject(with: Data($0))) as? [String: Any] }
    }

    static func claudeStatus(_ lines: [[String: Any]], quiet: TimeInterval) -> AgentSession.Status {
        for line in lines.reversed() {
            guard (line["isSidechain"] as? Bool) != true, let type = line["type"] as? String else { continue }
            let message = line["message"] as? [String: Any]
            if type == "user" {
                if let text = message?["content"] as? String, text.contains("[Request interrupted") { return .done }
                return quiet > 300 ? .done : .working
            }
            if type == "assistant" {
                let reason = message?["stop_reason"] as? String
                if reason == "end_turn" || reason == "stop_sequence" { return .done }
                if reason == "tool_use" { return quiet > 20 ? .waiting : .working }
                return quiet > 60 ? .done : .working
            }
        }
        return .done
    }

    static func codexStatus(_ lines: [[String: Any]], quiet: TimeInterval) -> AgentSession.Status {
        for line in lines.reversed() {
            let kind = (line["payload"] as? [String: Any])?["type"] as? String ?? ""
            if kind == "task_complete" || kind == "turn_aborted" { return .done }
            if kind == "task_started" || kind == "user_message" { break }
        }
        return quiet > 300 ? .done : (quiet > 45 ? .waiting : .working)
    }

    private static func codexFolder(_ head: Data) -> String? {
        // The first line can be longer than what was read, so look for the field itself.
        let text = String(decoding: head, as: UTF8.self)
        guard let range = text.range(of: #""cwd"\s*:\s*"[^"]+""#, options: .regularExpression) else { return nil }
        return text[range].components(separatedBy: "\"").dropLast().last
    }
}

@MainActor
final class AgentModel: ObservableObject {
    @Published private(set) var sessions: [AgentSession] = []
    let changed = PassthroughSubject<AgentSession, Never>()
    private let settings: Prefs
    private var scanning = false
    private var bag = Set<AnyCancellable>()

    var isWorking: Bool { sessions.contains { $0.status == .working } }

    init(settings: Prefs) {
        self.settings = settings
        Timer.publish(every: 3, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &bag)
        refresh()
    }

    func refresh() {
        guard settings.agents else {
            if !sessions.isEmpty { sessions = [] }
            return
        }
        guard !scanning else { return }
        scanning = true
        Task {
            let fresh = await Task.detached(priority: .utility) { AgentScanner.scan() }.value
            scanning = false
            guard settings.agents else { return }
            for session in fresh {
                let before = sessions.first { $0.id == session.id }?.status
                if before == .working && session.status != .working { changed.send(session) }
            }
            if fresh != sessions { sessions = fresh }
        }
    }
}
