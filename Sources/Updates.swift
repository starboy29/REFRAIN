import AppKit
import Combine
import Foundation

/// A newer version published on GitHub.
struct Release: Equatable {
    var version: String
    var page: URL
    var zip: URL
}

/// Two kinds of update. A copy built from source notices that the files next to it are newer.
/// A copy downloaded from GitHub asks GitHub whether a newer release exists.
@MainActor
final class UpdateModel: ObservableObject {
    enum State: Equatable { case current, waiting, failed }
    @Published private(set) var state = State.current
    @Published private(set) var release: Release?
    @Published private(set) var installing = false
    /// True while build.sh runs for a copy built from source.
    @Published private(set) var building = false
    private let settings: Prefs
    private var lastLookup = Date.distantPast
    private var bag = Set<AnyCancellable>()

    static let repository = "starboy29/Refrain"
    static var current: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }
    /// True when build.sh sits next to the app, which means it was built here.
    static var fromSource: Bool { FileManager.default.fileExists(atPath: script.path) }
    func setBuilding(_ on: Bool) { building = on }
    var hasUpdate: Bool { state != .current || release != nil }
    /// The words on the Update button in the island, if there should be one.
    var pillText: String? {
        if installing || building { return "Updating…" }
        if let release { return "Update \(release.version)" }
        return state == .waiting ? "Update" : nil
    }

    private static let folder = Bundle.main.bundleURL.deletingLastPathComponent()
    /// When the copy that is running now was built. The file on disk can be newer.
    private static let mine: Date? = Bundle.main.executableURL.flatMap { changed($0) }
    static let script = folder.appendingPathComponent("build.sh")

    init(settings: Prefs) {
        self.settings = settings
        _ = Self.mine               // read at the start, before an update can replace the file
        check()
        Timer.publish(every: 15, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.check() }
            .store(in: &bag)
    }

    func check() {
        let found = Self.read()
        if found != state { state = found }
        lookupIfDue()
    }

    // MARK: Releases on GitHub

    private struct Latest: Decodable {
        struct Asset: Decodable {
            var name: String
            var browser_download_url: String
            var size: Int
        }
        var tag_name: String
        var html_url: String
        var assets: [Asset]
    }

    private func lookupIfDue() {
        guard !Self.fromSource, settings.updateCheck, Date().timeIntervalSince(lastLookup) > 21_600 else { return }
        lastLookup = Date()
        Task { await lookup() }
    }

    /// Asks right now, whatever the setting says.
    func lookupNow() async {
        lastLookup = Date()
        await lookup()
    }

    private func lookup() async {
        guard let url = URL(string: "https://api.github.com/repos/\(Self.repository)/releases/latest") else { return }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Refrain/\(Self.current)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, data.count < 1_000_000,
              let latest = try? JSONDecoder().decode(Latest.self, from: data) else { return }
        let version = latest.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
        let prefix = "https://github.com/\(Self.repository)/releases/download/".lowercased()
        let asset = latest.assets.first { $0.name == "Refrain.zip" && $0.browser_download_url.lowercased().hasPrefix(prefix) && $0.size < 150_000_000 }
        guard Self.isNewer(version, than: Self.current), let asset, let zip = URL(string: asset.browser_download_url),
              let page = URL(string: latest.html_url), page.host == "github.com" else {
            release = nil
            return
        }
        release = Release(version: version, page: page, zip: zip)
    }

    static func isNewer(_ left: String, than right: String) -> Bool {
        let a: [Int] = left.split(separator: ".").map { Int($0) ?? 0 }
        let b: [Int] = right.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(a.count, b.count) {
            let x: Int = index < a.count ? a[index] : 0
            let y: Int = index < b.count ? b[index] : 0
            if x != y { return x > y }
        }
        return false
    }

    /// Downloads the release and checks it. Refrain then closes, and a small script puts the new copy in place and opens it.
    /// Returns the reason when it can't.
    func install() async -> String? {
        guard let release, !installing else { return nil }
        installing = true
        defer { installing = false }
        let files = FileManager.default
        let app = Bundle.main.bundleURL
        guard files.isWritableFile(atPath: app.deletingLastPathComponent().path) else {
            return "Move Refrain to Applications first."
        }
        let work = files.temporaryDirectory.appendingPathComponent("perch-update-\(UUID().uuidString)")
        guard (try? files.createDirectory(at: work, withIntermediateDirectories: true)) != nil,
              let (file, response) = try? await URLSession.shared.download(from: release.zip),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return "Couldn't download it." }
        let attributes = try? files.attributesOfItem(atPath: file.path)
        let size: Int = attributes?[.size] as? Int ?? 0
        let zip = work.appendingPathComponent("Refrain.zip")
        guard size > 0, size < 150_000_000, (try? files.moveItem(at: file, to: zip)) != nil,
              await runTool("/usr/bin/ditto", ["-x", "-k", zip.path, work.path]) != nil else {
            return "Couldn't open the download."
        }
        let fresh = work.appendingPathComponent("Refrain.app")
        let sameApp: Bool = Bundle(url: fresh)?.bundleIdentifier == Bundle.main.bundleIdentifier
        let version = Bundle(url: fresh)?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        guard sameApp, version == release.version,
              await runTool("/usr/bin/codesign", ["--verify", "--deep", "--strict", fresh.path]) != nil else {
            return "The download didn't pass its checks."
        }
        // The paths are passed as arguments, never put into the script text.
        let script = """
        while kill -0 "$1" 2>/dev/null; do sleep 0.2; done
        rm -rf "$2.old"
        mv "$2" "$2.old" || exit 1
        if mv "$3" "$2"; then rm -rf "$2.old"; else mv "$2.old" "$2"; fi
        open "$2"
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script, "sh", String(ProcessInfo.processInfo.processIdentifier), app.path, fresh.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return "Couldn't start the update." }
        NSApp.terminate(nil)
        return nil
    }

    private static func changed(_ url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    private static func read() -> State {
        guard let program = Bundle.main.executableURL, let built = changed(program), changed(script) != nil else { return .current }
        if let mine, built > mine { return .waiting }        // an old copy is still running
        let sources = folder.appendingPathComponent("Sources")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: sources.path)) ?? []
        guard let newest = names.compactMap({ changed(sources.appendingPathComponent($0)) }).max(), newest > built else { return .current }
        // A log that is newer than the files belongs to a build that tried them and stopped.
        let log = folder.appendingPathComponent("build.log")
        if let tried = changed(log), tried > newest,
           let text = try? String(contentsOf: log, encoding: .utf8), text.contains("error:") { return .failed }
        return .waiting
    }
}
