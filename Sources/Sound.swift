import AppKit
import AudioToolbox
import Combine
import CoreAudio

struct AudioApp: Identifiable, Equatable {
    var id: String          // bundle identifier
    var name: String
    var objects: [AudioObjectID]
    var isPlaying: Bool
}

enum EQPreset: String, CaseIterable {
    case flat = "Flat", bass = "Bass", vocal = "Vocal", bright = "Bright"
    var gains: [Float] {
        switch self {
        case .flat: return [0, 0, 0, 0, 0]
        case .bass: return [6, 3, 0, 0, 1]
        case .vocal: return [-3, 0, 4, 3, 0]
        case .bright: return [0, 0, 0, 3, 6]
        }
    }
}

private func audioValue<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ initial: T) -> T? {
    var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                             mElement: kAudioObjectPropertyElementMain)
    var size = UInt32(MemoryLayout<T>.size)
    var value = initial
    let status = withUnsafeMutablePointer(to: &value) {
        AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0)
    }
    return status == noErr ? value : nil
}

private func audioText(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
    let empty: Unmanaged<CFString>? = nil
    guard let answer = audioValue(object, selector, empty), let text = answer else { return nil }
    return text.takeRetainedValue() as String
}

/// Name of the speakers or headphones in use.
func defaultOutputName() -> String? {
    let none = AudioObjectID(kAudioObjectUnknown)
    guard let device = audioValue(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, none)
    else { return nil }
    return audioText(device, kAudioDevicePropertyDeviceUID)
}

typealias TapDevice = (tap: AudioObjectID, device: AudioObjectID, rate: Double)

/// Joins a tap and the real output into one private device that can be read and played to.
func makeTapDevice(_ description: CATapDescription, output: String, name: String) -> TapDevice? {
    var tap = AudioObjectID(kAudioObjectUnknown)
    guard AudioHardwareCreateProcessTap(description, &tap) == noErr else { return nil }
    let settings: [String: Any] = [
        kAudioAggregateDeviceNameKey: name,
        kAudioAggregateDeviceUIDKey: UUID().uuidString,
        kAudioAggregateDeviceMainSubDeviceKey: output,
        kAudioAggregateDeviceIsPrivateKey: true,
        kAudioAggregateDeviceIsStackedKey: false,
        kAudioAggregateDeviceTapAutoStartKey: true,
        kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: output]],
        kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString,
                                           kAudioSubTapDriftCompensationKey: true] as [String: Any]]
    ]
    var device = AudioObjectID(kAudioObjectUnknown)
    guard AudioHardwareCreateAggregateDevice(settings as CFDictionary, &device) == noErr else {
        AudioHardwareDestroyProcessTap(tap)
        return nil
    }
    // The filters must match the combined device, not the app.
    let rate = audioValue(device, kAudioDevicePropertyNominalSampleRate, Float64(48000)) ?? 48000
    return (tap: tap, device: device, rate: rate)
}

func removeTapDevice(_ parts: TapDevice) {
    AudioHardwareDestroyAggregateDevice(parts.device)
    AudioHardwareDestroyProcessTap(parts.tap)
}

/// One equalised app: its own sound is muted, filtered, then played to the same output.
private final class EQChannel {
    let objects: [AudioObjectID]
    let output: String
    let started = Date()
    private let eq: OpaquePointer
    private let parts: TapDevice

    init?(objects: [AudioObjectID], output: String, gains: [Float]) {
        self.objects = objects
        self.output = output

        let description = CATapDescription(stereoMixdownOfProcesses: objects)
        description.uuid = UUID()
        description.isPrivate = true
        description.muteBehavior = .mutedWhenTapped
        guard let parts = makeTapDevice(description, output: output, name: "Refrain EQ") else { return nil }
        guard let newEQ = perch_eq_create(parts.rate) else { removeTapDevice(parts); return nil }
        for (band, gain) in gains.enumerated() { perch_eq_set_gain(newEQ, Int32(band), gain) }
        guard perch_eq_start(newEQ, parts.device) == 0 else {
            perch_eq_destroy(newEQ)
            removeTapDevice(parts)
            return nil
        }
        eq = newEQ
        self.parts = parts
    }

    var heardSound: Bool { perch_eq_peak(eq) > 0 }
    func set(_ gains: [Float]) {
        for (band, gain) in gains.enumerated() { perch_eq_set_gain(eq, Int32(band), gain) }
    }
    deinit {
        perch_eq_destroy(eq)
        removeTapDevice(parts)
    }
}

@MainActor
final class SoundModel: ObservableObject {
    static let bandNames = ["60", "230", "910", "3.6k", "14k"]
    @Published private(set) var apps: [AudioApp] = []
    @Published private(set) var enabled: Set<String> = []
    @Published private(set) var gains: [String: [Float]]
    @Published private(set) var message: String?
    @Published var chosen: String?

    private var channels: [String: EQChannel] = [:]
    private var bag = Set<AnyCancellable>()

    init() {
        gains = UserDefaults.standard.dictionary(forKey: "eq") as? [String: [Float]] ?? [:]
        Timer.publish(every: 2, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in
                guard let self, !self.enabled.isEmpty else { return }
                self.refresh()
            }
            .store(in: &bag)
    }

    func gains(for app: String) -> [Float] {
        let saved = gains[app] ?? []
        return saved.count == Self.bandNames.count ? saved : EQPreset.flat.gains
    }

    func setGains(_ values: [Float], for app: String) {
        gains[app] = values
        UserDefaults.standard.set(gains, forKey: "eq")
        channels[app]?.set(values)
    }

    func toggle(_ app: String) {
        message = nil
        if enabled.contains(app) {
            enabled.remove(app)
            channels[app] = nil
        } else {
            enabled.insert(app)
            refresh()
        }
    }

    func stopAll() {
        enabled = []
        channels = [:]
    }

    func refresh() {
        let found = Self.findApps()
        if found != apps { apps = found }
        guard !enabled.isEmpty else { return }
        guard let output = defaultOutputName() else { return }

        for id in enabled {
            guard let app = found.first(where: { $0.id == id }) else { channels[id] = nil; continue }
            if let channel = channels[id] {
                // Without permission macOS hands over silence, which would leave the app muted. Give its sound back.
                if app.isPlaying, !channel.heardSound, Date().timeIntervalSince(channel.started) > 5 {
                    enabled.remove(id)
                    channels[id] = nil
                    message = "No sound arrived from \(app.name). Allow Refrain under System Audio Recording, then try while it plays."
                    continue
                }
                if channel.objects == app.objects && channel.output == output { continue }
                channels[id] = nil      // new helper process or new headphones
            }
            channels[id] = EQChannel(objects: app.objects, output: output, gains: gains(for: id))
            if channels[id] == nil {
                enabled.remove(id)
                message = "macOS didn't allow the equaliser for \(app.name)."
            }
        }
    }

    private static func findApps() -> [AudioApp] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var objects = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &objects) == noErr else { return [] }

        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        var result: [String: AudioApp] = [:]
        for object in objects {
            guard let bundle = audioText(object, kAudioProcessPropertyBundleID), !bundle.isEmpty else { continue }
            // Browsers play through helpers, so match those back to the app you can see.
            let wanted = bundle.hasPrefix("com.apple.WebKit") ? "com.apple.Safari" : bundle
            guard let owner = running.first(where: { app in
                guard let id = app.bundleIdentifier else { return false }
                return wanted == id || wanted.hasPrefix(id + ".")
            }), let id = owner.bundleIdentifier else { continue }
            let playing = (audioValue(object, kAudioProcessPropertyIsRunningOutput, UInt32(0)) ?? 0) != 0
            var app = result[id] ?? AudioApp(id: id, name: owner.localizedName ?? id, objects: [], isPlaying: false)
            app.objects.append(object)
            app.isPlaying = app.isPlaying || playing
            result[id] = app
        }
        return result.values
            .map { app in
                var sorted = app
                sorted.objects.sort()
                return sorted
            }
            .sorted { $0.isPlaying != $1.isPlaying ? $0.isPlaying : $0.name < $1.name }
    }
}
