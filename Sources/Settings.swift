import AppKit
import Combine

enum Look: String, CaseIterable {
    case dark, glass, light
    var title: String { rawValue.capitalized }
}

@MainActor
final class Prefs: ObservableObject {
    private let store = UserDefaults.standard
    @Published var look: Look { didSet { store.set(look.rawValue, forKey: "look") } }
    @Published var lyrics: Bool { didSet { store.set(lyrics, forKey: "lyrics") } }
    @Published var haptics: Bool { didSet { store.set(haptics, forKey: "haptics") } }

    @Published var weather: Bool { didSet { store.set(weather, forKey: "weather") } }
    @Published var city: String { didSet { store.set(city, forKey: "city") } }
    @Published var agents: Bool { didSet { store.set(agents, forKey: "agents") } }
    @Published var lockPlayer: Bool { didSet { store.set(lockPlayer, forKey: "lockPlayer") } }
    @Published var lockLook: LockLook { didSet { store.set(lockLook.rawValue, forKey: "lockLook") } }
    @Published var motion: Bool { didSet { store.set(motion, forKey: "motion") } }
    @Published var corners: Bool { didSet { store.set(corners, forKey: "corners") } }
    @Published var welcomed: Bool { didSet { store.set(welcomed, forKey: "welcomed") } }
    @Published var updateCheck: Bool { didSet { store.set(updateCheck, forKey: "updateCheck") } }

    init() {
        look = Look(rawValue: UserDefaults.standard.string(forKey: "look") ?? "") ?? .dark
        lyrics = UserDefaults.standard.object(forKey: "lyrics") as? Bool ?? true
        haptics = UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true
        weather = UserDefaults.standard.object(forKey: "weather") as? Bool ?? true
        city = UserDefaults.standard.string(forKey: "city") ?? ""
        agents = UserDefaults.standard.object(forKey: "agents") as? Bool ?? true
        lockPlayer = UserDefaults.standard.object(forKey: "lockPlayer") as? Bool ?? true
        let savedLook = UserDefaults.standard.string(forKey: "lockLook") ?? ""
        lockLook = ["arena", "lights"].contains(savedLook) ? .words : (LockLook(rawValue: savedLook) ?? .cover)
        motion = UserDefaults.standard.object(forKey: "motion") as? Bool ?? true
        corners = UserDefaults.standard.object(forKey: "corners") as? Bool ?? false
        welcomed = UserDefaults.standard.object(forKey: "welcomed") as? Bool ?? false
        updateCheck = UserDefaults.standard.object(forKey: "updateCheck") as? Bool ?? true
    }

    func tap() {
        guard haptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
}
