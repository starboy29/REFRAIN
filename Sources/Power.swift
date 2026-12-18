import AppKit
import Combine
import IOKit.ps

struct Headphones: Equatable {
    var name: String
    var percent: Int
}

@MainActor
final class PowerModel: ObservableObject {
    @Published private(set) var percent: Int?
    @Published private(set) var pluggedIn = false
    @Published private(set) var headphones: Headphones?
    /// Fires when the charger is connected or removed.
    let chargerChanged = PassthroughSubject<Void, Never>()

    private var bag = Set<AnyCancellable>()
    private var lastHeadphoneCheck = Date.distantPast

    init() {
        read(announce: false)
        Timer.publish(every: 2, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.read(announce: true) }
            .store(in: &bag)
    }

    private func read(announce: Bool) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for source in list {
            guard let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  let level = details["Current Capacity"] as? Int else { continue }
            let plugged = (details["Power Source State"] as? String) == "AC Power"
            let changed = plugged != pluggedIn
            if percent != level { percent = level }
            if changed { pluggedIn = plugged }
            if changed && announce { chargerChanged.send() }
            return
        }
    }

    /// Asked for when the island opens, at most once a minute, because the report is slow.
    func checkHeadphones() {
        guard Date().timeIntervalSince(lastHeadphoneCheck) > 60 else { return }
        lastHeadphoneCheck = Date()
        Task {
            guard let data = await runTool("/usr/sbin/system_profiler", ["SPBluetoothDataType", "-json"]) else { return }
            headphones = Self.parse(data)
        }
    }

    private static func parse(_ data: Data) -> Headphones? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [[String: Any]] else { return nil }
        for section in sections {
            for entry in section["device_connected"] as? [[String: Any]] ?? [] {
                for (name, value) in entry {
                    guard let details = value as? [String: Any],
                          (details["device_minorType"] as? String ?? "").contains("Head") else { continue }
                    let keys = ["device_batteryLevelLeft", "device_batteryLevelRight", "device_batteryLevelMain"]
                    let levels = keys.compactMap { key -> Int? in
                        guard let text = details[key] as? String else { return nil }
                        return Int(text.filter(\.isNumber))
                    }
                    if let lowest = levels.min() { return Headphones(name: name, percent: lowest) }
                }
            }
        }
        return nil
    }
}

@MainActor
final class ShelfModel: ObservableObject {
    /// Links to the originals. Nothing is copied, moved or deleted.
    @Published private(set) var files: [URL] = []

    init() {
        let paths = UserDefaults.standard.stringArray(forKey: "shelf") ?? []
        files = paths.filter { FileManager.default.fileExists(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    func add(_ urls: [URL]) {
        for url in urls where url.isFileURL && !files.contains(url) { files.append(url) }
        save()
    }
    func remove(_ url: URL) {
        files.removeAll { $0 == url }
        save()
    }
    func clear() {
        files = []
        save()
    }
    private func save() { UserDefaults.standard.set(files.map(\.path), forKey: "shelf") }
}
