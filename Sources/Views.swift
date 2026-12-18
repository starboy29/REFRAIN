import AppKit
import SwiftUI

/// Flares outward at the top edge and rounds at the bottom, so it reads as part of the notch.
struct IslandShape: Shape {
    var flare: CGFloat
    var radius: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(flare, radius) }
        set { flare = newValue.first; radius = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX - flare, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY + flare), control: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - radius))
        p.addQuadCurve(to: CGPoint(x: r.minX + radius, y: r.maxY), control: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - radius, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY - radius), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + flare))
        p.addQuadCurve(to: CGPoint(x: r.maxX + flare, y: r.minY), control: CGPoint(x: r.maxX, y: r.minY))
        p.closeSubpath()
        return p
    }
}

struct Blur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

struct IslandView: View {
    @ObservedObject var state: IslandState
    @ObservedObject private var settings: Prefs
    @ObservedObject private var music: MusicModel
    @ObservedObject private var agents: AgentModel
    private let models: Models

    init(state: IslandState, models: Models) {
        self.state = state
        self.models = models
        settings = models.settings
        music = models.music
        agents = models.agents
    }

    private var lightOpen: Bool { state.expanded && settings.look == .light }

    var body: some View {
        let size = state.size(active: music.isPlaying || agents.isWorking)
        let shape = IslandShape(flare: state.expanded ? 10 : 5, radius: state.expanded ? 26 : 11)

        ZStack(alignment: .top) {
            surface(shape)
            if state.expanded {
                OpenIsland(state: state, models: models)
                    .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
            } else {
                closedContent.transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .overlay {
            if state.dropTargeted { shape.stroke(music.accent, lineWidth: 2) }
        }
        .dropDestination(for: URL.self) { urls, _ in
            models.shelf.add(urls)
            settings.tap()
            return true
        } isTargeted: { targeted in
            state.dropTargeted = targeted
            if targeted { state.tab = .shelf }
        }
        .environment(\.colorScheme, lightOpen ? .light : .dark)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: music.isPlaying || agents.isWorking)
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func surface(_ shape: IslandShape) -> some View {
        // Closed, it is always black so that it disappears into the notch.
        if state.expanded && settings.look == .glass {
            ZStack {
                Blur().clipShape(shape)
                shape.fill(Color.black.opacity(0.35))
                shape.stroke(Color.white.opacity(0.16), lineWidth: 1)
            }
        } else {
            shape.fill(lightOpen ? Color(white: 0.96) : Color.black)
                .shadow(color: .black.opacity(state.expanded ? 0.35 : 0), radius: 14, y: 5)
        }
    }

    @ViewBuilder
    private var closedContent: some View {
        if let banner = state.banner {
            HStack(spacing: 0) {
                Label(banner.text, systemImage: banner.symbol)
                    .frame(width: 118, alignment: .leading)
                Spacer(minLength: state.notch.width)
                Text(banner.detail).monospacedDigit().truncationMode(.middle)
                    .frame(width: 118, alignment: .trailing)
            }
            .lineLimit(1)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(banner.color)
            .padding(.horizontal, 10)
            .frame(height: state.notch.height)
        } else if music.isPlaying {
            HStack {
                Cover(image: music.artwork, size: state.notch.height - 12, radius: 5)
                Spacer()
                Bars(color: music.accent, playing: true).frame(width: 18, height: 14)
            }
            .padding(.horizontal, 11)
            .frame(height: state.notch.height)
        } else if agents.isWorking {
            HStack {
                Image(systemName: "terminal.fill").font(.system(size: 12))
                Spacer()
                Bars(color: .blue, playing: true).frame(width: 18, height: 14)
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 11)
            .frame(height: state.notch.height)
        }
    }
}

extension Notification.Name {
    /// Asks for the settings menu, which also sits under the bird in the menu bar.
    static let perchMenu = Notification.Name("PerchShowMenu")
    /// The Update button in the island was pressed.
    static let perchUpdate = Notification.Name("PerchUpdate")
}

struct OpenIsland: View {
    @ObservedObject var state: IslandState
    @ObservedObject private var power: PowerModel
    @ObservedObject private var weather: WeatherModel
    @ObservedObject private var focus: FocusModel
    @ObservedObject private var updates: UpdateModel
    private let models: Models

    init(state: IslandState, models: Models) {
        self.state = state
        self.models = models
        power = models.power
        weather = models.weather
        focus = models.focus
        updates = models.updates
    }

    var body: some View {
        VStack(spacing: 10) {
            // Sits either side of the camera.
            HStack(spacing: 2) {
                tabButton(.music, "music.note", "Music")
                tabButton(.shelf, "tray.full", "Shelf")
                tabButton(.sound, "slider.vertical.3", "Equaliser")
                tabButton(.agents, "terminal", "Coding assistants")
                tabButton(.welcome, "hand.wave", "Welcome")
                Button { NotificationCenter.default.post(name: .perchMenu, object: nil) } label: {
                    Image(systemName: updates.state == .failed ? "exclamationmark.triangle.fill" : "gearshape.fill")
                        .foregroundStyle(updates.state == .failed ? Color.orange : Color.secondary)
                        .frame(width: 26, height: 22).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Settings and updates")
                .accessibilityLabel("Settings and updates")
                Spacer()
                if let label = updates.pillText {
                    Button { NotificationCenter.default.post(name: .perchUpdate, object: nil) } label: {
                        Text(label).font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(Color.accentColor))
                            .foregroundStyle(Color.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(updates.installing || updates.building)
                    .help("Install the new version")
                    .accessibilityLabel(label)
                }
                if let name = focus.name { Image(systemName: "moon.fill").help(name) }
                if let now = weather.now {
                    Label("\(now.degrees)°", systemImage: now.symbol).help("\(now.summary) in \(models.settings.city)")
                }
                if let headphones = power.headphones {
                    Label("\(headphones.percent)%", systemImage: "headphones").help(headphones.name)
                }
                if let percent = power.percent {
                    Label("\(percent)%", systemImage: power.pluggedIn ? "battery.100percent.bolt" : "battery.75percent")
                }
            }
            .font(.system(size: 11, weight: .medium))
            .labelStyle(TightLabel())
            .foregroundStyle(.secondary)
            .frame(height: max(state.notch.height, 28))

            switch state.tab {
            case .music: MusicTab(settings: models.settings, music: models.music)
            case .shelf: ShelfTab(shelf: models.shelf)
            case .sound: SoundTab(sound: models.sound)
            case .agents: AgentsTab(agents: models.agents)
            case .welcome:
                WelcomeTab(state: state, settings: models.settings, weather: models.weather)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .frame(width: IslandState.openSize.width, height: IslandState.openSize.height, alignment: .top)
    }

    private func tabButton(_ tab: IslandTab, _ symbol: String, _ name: String) -> some View {
        Button { state.tab = tab } label: {
            Image(systemName: symbol)
                .frame(width: 26, height: 22)
                .background(Capsule().fill(Color.primary.opacity(state.tab == tab ? 0.16 : 0)))
                .foregroundStyle(state.tab == tab ? Color.primary : Color.secondary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
    }
}

struct MusicTab: View {
    @ObservedObject var settings: Prefs
    @ObservedObject var music: MusicModel

    var body: some View {
        if let track = music.track {
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 12) {
                        Button { music.openPlayer() } label: { Cover(image: music.artwork, size: 64, radius: 10) }
                            .buttonStyle(.plain)
                            .help("Open \(music.source?.name ?? "player")")
                        VStack(alignment: .leading, spacing: 3) {
                            Text(track.title).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                            Text(track.artist).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    Scrubber(music: music, duration: track.duration)
                    PlayerControls(music: music)
                }
                .frame(width: 270)
                LyricsView(music: music, enabled: settings.lyrics)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        } else {
            VStack(spacing: 8) {
                Text(music.needsPermission ? "Refrain can't reach your music app" : "Nothing playing")
                    .font(.system(size: 14, weight: .semibold))
                Text(music.needsPermission
                     ? "Choose Allow music control… from the gear above and turn on your player."
                     : "Play something in Spotify, Apple Music or your browser.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                if !music.needsPermission {
                    Button("Open Spotify") { music.openPlayer() }.controlSize(.small)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct PlayerControls: View {
    @ObservedObject var music: MusicModel

    var body: some View {
        HStack(spacing: 26) {
            control("backward.fill", "Previous", 15) { music.previous() }
            control(music.isPlaying ? "pause.fill" : "play.fill", music.isPlaying ? "Pause" : "Play", 21) { music.playPause() }
            control("forward.fill", "Next", 15) { music.next() }
        }
        .frame(maxWidth: .infinity)
    }

    private func control(_ symbol: String, _ name: String, _ size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size))
                .frame(width: 32, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }
}

struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 2) { configuration.icon; configuration.title }
    }
}

struct Scrubber: View {
    @ObservedObject var music: MusicModel
    let duration: Double
    var tint = Color.primary

    private var dragging: Double? { music.scrubTarget }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let position = dragging ?? music.position(at: context.date)
            let part = duration > 0 ? min(max(position / duration, 0), 1) : 0
            VStack(spacing: 3) {
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.18))
                        Capsule().fill(tint.opacity(0.9))
                            .frame(width: geometry.size.width * CGFloat(part))
                    }
                    .frame(height: dragging == nil ? 4 : 7)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                guard duration > 0 else { return }
                                let ratio = min(max(value.location.x / max(geometry.size.width, 1), 0), 1)
                                music.scrubTarget = Double(ratio) * duration
                            }
                            .onEnded { _ in
                                if let target = dragging { music.seek(to: target) }
                                music.scrubTarget = nil
                            }
                    )
                }
                .frame(height: 12)
                HStack {
                    Text(timeText(position))
                    Spacer()
                    Text(duration > 0 ? "-" + timeText(duration - position) : "Live")
                }
                .font(.system(size: 10)).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }
}

struct LyricsView: View {
    @ObservedObject var music: MusicModel
    let enabled: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if music.lyrics.isEmpty {
            Text(enabled ? "No synced lyrics for this track" : "Lyrics are off")
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .frame(maxHeight: .infinity)
        } else {
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                let current = LRC.index(in: music.lyrics, at: music.position(at: context.date)) ?? -1
                let first = max(current, 0)
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(music.lyrics[first..<min(first + 4, music.lyrics.count)]) { line in
                        Button { music.seek(to: line.time) } label: {
                            Text(line.text.isEmpty ? "♪" : line.text)
                                .font(.system(size: line.id == current ? 15 : 12, weight: .semibold))
                                .foregroundStyle(color(for: line.id == current))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .animation(.easeOut(duration: 0.25), value: current)
            }
            .clipped()
        }
    }

    private func color(for isCurrent: Bool) -> Color {
        if !isCurrent { return Color.primary.opacity(0.45) }
        return scheme == .light ? Color.primary : music.accent
    }
}

struct ShelfTab: View {
    @ObservedObject var shelf: ShelfModel

    var body: some View {
        if shelf.files.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "tray.and.arrow.down").font(.system(size: 24))
                Text("Drop files here to keep them handy").font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .trailing, spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(shelf.files, id: \.self) { url in item(url) }
                    }
                }
                .frame(maxHeight: .infinity)
                Button("Clear shelf") { shelf.clear() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }

    private func item(_ url: URL) -> some View {
        VStack(spacing: 5) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable().frame(width: 52, height: 52)
            Text(url.lastPathComponent)
                .font(.system(size: 10)).lineLimit(2).truncationMode(.middle)
                .multilineTextAlignment(.center)
        }
        .frame(width: 82)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .onDrag { NSItemProvider(object: url as NSURL) }
        .contextMenu {
            Button("Open") { NSWorkspace.shared.open(url) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Button("Remove from shelf") { shelf.remove(url) }
        }
        .help(url.path)
    }
}

struct Cover: View {
    let image: NSImage?
    let size: CGFloat
    let radius: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.primary.opacity(0.14)
                    Image(systemName: "music.note").font(.system(size: size * 0.4)).foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

struct Bars: View {
    let color: Color
    let playing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: !playing || reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2) {
                ForEach(0..<4, id: \.self) { index in
                    Capsule().fill(color).frame(width: 3, height: height(index, time))
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func height(_ index: Int, _ time: Double) -> CGFloat {
        let speed = 4.0 + Double(index) * 1.3
        let wave = (sin(time * speed + Double(index) * 1.7) + 1) / 2
        return CGFloat(4 + wave * 10)
    }
}
