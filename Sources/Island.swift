import AppKit
import Combine
import SwiftUI

enum IslandTab { case music, shelf, sound, agents, welcome }

/// A short message that slides out either side of the notch.
struct Banner: Equatable {
    var symbol: String
    var text: String
    var detail: String
    var color: Color
    /// Stays on the notch until hideBanner() is called.
    var sticky = false
}

@MainActor
struct Models {
    let settings: Prefs
    let music: MusicModel
    let power: PowerModel
    let shelf: ShelfModel
    let weather: WeatherModel
    let focus: FocusModel
    let agents: AgentModel
    let sound: SoundModel
    let meter: MeterModel
    let updates: UpdateModel

    init() {
        settings = Prefs()
        music = MusicModel(settings: settings)
        power = PowerModel()
        shelf = ShelfModel()
        weather = WeatherModel(settings: settings)
        focus = FocusModel()
        agents = AgentModel(settings: settings)
        sound = SoundModel()
        meter = MeterModel()
        updates = UpdateModel(settings: settings)
    }
}

@MainActor
final class IslandState: ObservableObject {
    @Published var expanded = false
    @Published var banner: Banner?
    @Published var dropTargeted = false
    @Published var welcomeStep = 0
    @Published var tab: IslandTab = UserDefaults.standard.bool(forKey: "welcomed") ? .music : .welcome
    @Published var notch = CGSize(width: 190, height: 32)

    static let openSize = CGSize(width: 580, height: 224)
    static let panelSize = CGSize(width: 660, height: 270)

    func size(active: Bool) -> CGSize {
        if expanded { return Self.openSize }
        if banner != nil { return CGSize(width: notch.width + 260, height: notch.height) }
        if active { return CGSize(width: notch.width + 84, height: notch.height) }
        return notch
    }
}

final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // AppKit would otherwise push the window down below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class IslandController {
    private let state = IslandState()
    private let models: Models
    private let panel: IslandPanel
    private var bag = Set<AnyCancellable>()
    private var enteredAt: Date?
    private var leftAt: Date?
    private var menuOpen = false
    private var bannerHide: Task<Void, Never>?

    /// Starts the welcome again from its first step. It opens the next time the notch does.
    func showWelcome() {
        models.settings.welcomed = false
        state.welcomeStep = 0
        state.tab = .welcome
    }

    init(models: Models) {
        self.models = models
        panel = IslandPanel(contentRect: NSRect(origin: .zero, size: IslandState.panelSize),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]

        let view = FirstClickHostingView(rootView: IslandView(state: state, models: models))
        view.sizingOptions = []
        view.safeAreaRegions = []
        panel.contentView = view
        place()
        panel.orderFrontRegardless()

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.place() }
            .store(in: &bag)
        listenForNews()
        NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)
            .sink { [weak self] _ in self?.menuOpen = true }
            .store(in: &bag)
        NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)
            .sink { [weak self] _ in self?.menuOpen = false }
            .store(in: &bag)
        // Polling the pointer also works while a file is being dragged, when mouse events stop arriving.
        Timer.publish(every: 0.07, tolerance: 0.02, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.trackPointer() }
            .store(in: &bag)
    }

    private func place() {
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 })
                ?? NSScreen.screens.first else { return }
        let top = screen.safeAreaInsets.top
        if top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            state.notch = CGSize(width: screen.frame.width - left.width - right.width + 4, height: top)
        } else {
            let bar = screen.frame.maxY - screen.visibleFrame.maxY
            state.notch = CGSize(width: 170, height: max(24, min(bar, 38)))
        }
        let size = IslandState.panelSize
        panel.setFrame(NSRect(x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height,
                              width: size.width, height: size.height), display: true)
    }

    private func trackPointer() {
        let size = state.size(active: models.music.isPlaying || models.agents.isWorking)
        let slack: CGFloat = state.expanded ? 10 : 0
        // Two extra points at the top, because the pointer can rest on the very edge of the screen.
        let area = NSRect(x: panel.frame.midX - size.width / 2 - slack,
                          y: panel.frame.maxY - size.height - slack,
                          width: size.width + slack * 2, height: size.height + slack + 2)
        let inside = area.contains(NSEvent.mouseLocation)
        let now = Date()

        if inside {
            leftAt = nil
            if enteredAt == nil { enteredAt = now }
            if !state.expanded, now.timeIntervalSince(enteredAt ?? now) > 0.12 { setExpanded(true) }
        } else {
            enteredAt = nil
            if state.expanded {
                if leftAt == nil { leftAt = now }
                // Stays open while a button is held, so that scrubbing or dragging isn't cut off.
                if NSEvent.pressedMouseButtons == 0, !menuOpen, now.timeIntervalSince(leftAt ?? now) > 0.25 { setExpanded(false) }
            }
        }
        // Clicks reach the apps underneath unless the island is open.
        let ignore = !state.expanded
        if panel.ignoresMouseEvents != ignore { panel.ignoresMouseEvents = ignore }
    }

    private func setExpanded(_ open: Bool) {
        withAnimation(.spring(response: 0.36, dampingFraction: open ? 0.78 : 0.9)) { state.expanded = open }
        if open {
            models.settings.tap()
            models.power.checkHeadphones()
            models.music.refresh()
        }
    }

    private func listenForNews() {
        let power = models.power
        power.chargerChanged
            .sink { [weak self] _ in
                let on = power.pluggedIn
                self?.show(Banner(symbol: on ? "bolt.fill" : "powerplug", text: on ? "Charging" : "Unplugged",
                                  detail: "\(power.percent ?? 0)%", color: on ? .green : .white))
            }
            .store(in: &bag)
        models.agents.changed
            .sink { [weak self] session in
                self?.show(Banner(symbol: session.status.symbol, text: session.status.title,
                                  detail: session.project, color: session.status.color))
            }
            .store(in: &bag)
        models.focus.$name
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] name in
                self?.show(Banner(symbol: name == nil ? "moon" : "moon.fill", text: name ?? "Focus",
                                  detail: name == nil ? "Off" : "On", color: .indigo))
            }
            .store(in: &bag)
    }

    func hideBanner() {
        bannerHide?.cancel()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { state.banner = nil }
    }

    func show(_ banner: Banner) {
        bannerHide?.cancel()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { state.banner = banner }
        if banner.sticky { return }
        bannerHide = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled, let self else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { self.state.banner = nil }
        }
    }
}
