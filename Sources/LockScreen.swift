import AppKit
import Combine
import SwiftUI

/// Lifts a window above the lock screen. Uses private macOS calls, looked up while running,
/// so if Apple removes them the lock screen card just doesn't appear.
/// The approach was worked out by the SkyLightWindow project (Lakr233).
@MainActor
enum LockLayer {
    private typealias Connection = @convention(c) () -> Int32
    private typealias Create = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias Level = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias Show = @convention(c) (Int32, CFArray) -> Int32
    private typealias Move = @convention(c) (Int32, Int32, CFArray, Int32) -> Int32

    private static let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
    private static var space: (connection: Int32, id: Int32)?

    private static func find<T>(_ name: String, _ type: T.Type) -> T? {
        guard let library, let symbol = dlsym(library, name) else { return nil }
        return unsafeBitCast(symbol, to: type)
    }

    static func raise(_ window: NSWindow) {
        if space == nil, let connect = find("SLSMainConnectionID", Connection.self),
           let create = find("SLSSpaceCreate", Create.self),
           let level = find("SLSSpaceSetAbsoluteLevel", Level.self),
           let show = find("SLSShowSpaces", Show.self) {
            let connection = connect()
            let id = create(connection, 1, 0)
            guard id != 0 else { return }
            _ = level(connection, id, 400)
            _ = show(connection, [NSNumber(value: id)] as CFArray)
            space = (connection, id)
        }
        guard let space, let move = find("SLSSpaceAddWindowsAndRemoveFromSpaces", Move.self) else { return }
        _ = move(space.connection, space.id, [NSNumber(value: window.windowNumber)] as CFArray, 7)
    }
}

enum LockLook: String, CaseIterable {
    case cover, stage, words
    var title: String { rawValue.capitalized }
    /// Slim player at the bottom, with the rest of the screen left to the words.
    var isWide: Bool { self == .stage || self == .words }
}

/// Full-screen player for the lock screen: a backdrop that never takes clicks, and the player on top of it.
/// The bottom of the screen stays clear, so the password box can always be seen and clicked.
@MainActor
final class LockScreenController {
    /// Share of the screen height, from the bottom, that is left to macOS.
    static let clearShare: CGFloat = 0.27

    private let models: Models
    private var panels: [NSPanel] = []
    private var locked = false
    private var previewing = false
    private var dismissed = false
    private var bag = Set<AnyCancellable>()

    init(models: Models) {
        self.models = models
        let center = DistributedNotificationCenter.default()
        center.publisher(for: Notification.Name("com.apple.screenIsLocked"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.setLocked(true) }
            .store(in: &bag)
        center.publisher(for: Notification.Name("com.apple.screenIsUnlocked"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.setLocked(false) }
            .store(in: &bag)
        models.music.$track
            .map { $0 != nil }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &bag)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.closeAll()
                self?.update()
            }
            .store(in: &bag)
    }

    /// Shows the same screen without locking. The close button ends it.
    func preview() {
        closeAll()
        previewing = true
        update()
    }

    private func setLocked(_ value: Bool) {
        locked = value
        models.meter.wall.isLocked = value
        dismissed = false
        previewing = false
        closeAll()
        update()
    }

    private func dismiss() {
        dismissed = true
        previewing = false
        closeAll()
    }

    private func closeAll() {
        models.meter.stop()
        for panel in panels { panel.close() }
        panels = []
    }

    private func update() {
        let allowed = previewing || (locked && models.settings.lockPlayer && !dismissed)
        guard allowed, models.music.track != nil else { closeAll(); return }
        guard panels.isEmpty else { return }
        models.music.loadPlayerOptions()
        if models.settings.motion { models.meter.start() }

        for screen in NSScreen.screens {
            let full = screen.frame
            let backdrop = makePanel(full, level: 4)
            backdrop.ignoresMouseEvents = true
            backdrop.contentView = hosting(LockBackdrop(music: models.music, settings: models.settings,
                                                        meter: models.meter))

            let clear = full.height * Self.clearShare
            let upper = NSRect(x: full.minX, y: full.minY + clear, width: full.width, height: full.height - clear)
            let player = makePanel(upper, level: 5)
            player.contentView = hosting(LockPlayer(music: models.music, settings: models.settings, meter: models.meter,
                                                    topInset: screen.safeAreaInsets.top,
                                                    close: { [weak self] in self?.dismiss() }))
            for (panel, frame) in [(backdrop, full), (player, upper)] {
                panel.setFrame(frame, display: true)
                panel.orderFrontRegardless()
                if locked { LockLayer.raise(panel) }
                panels.append(panel)
            }
        }
    }

    private func hosting<Content: View>(_ view: Content) -> NSView {
        let host = FirstClickHostingView(rootView: view)
        host.sizingOptions = []
        host.safeAreaRegions = []
        return host
    }

    private func makePanel(_ frame: NSRect, level: Int) -> NSPanel {
        let panel = IslandPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + level)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        return panel
    }
}

struct LockBackdrop: View {
    @ObservedObject var music: MusicModel
    @ObservedObject var settings: Prefs
    let meter: MeterModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if settings.lockLook == .words {
                    WordShow(music: music, meter: meter, wall: meter.wall, moving: settings.motion && !reduceMotion)
                } else {
                    picture(geometry.size).mask(LockFade())
                    if settings.motion && !reduceMotion {
                        MusicShapes(music: music, meter: meter)
                        Pulse(music: music, meter: meter, amount: 0, dims: true) { EdgeLight(colors: music.palette) }
                    } else {
                        EdgeLight(colors: music.palette)
                    }
                }
            }
        }
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .animation(.easeInOut(duration: 0.8), value: music.track?.key)
    }

    private func picture(_ size: CGSize) -> some View {
        ZStack {
            Color.black
            if let image = music.artwork {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                    .frame(width: size.width, height: size.height)
                    .blur(radius: 5, opaque: true)
                    .clipped()
            }
            Color.black.opacity(0.55)
        }
        .frame(width: size.width, height: size.height)
    }
}

/// Fades the picture out above the password box.
struct LockFade: View {
    var body: some View {
        LinearGradient(stops: [.init(color: .black, location: 0),
                               .init(color: .black, location: 0.6),
                               .init(color: .clear, location: 1 - LockScreenController.clearShare)],
                       startPoint: .top, endPoint: .bottom)
    }
}

/// Soft light around the screen in the colours of the cover.
struct EdgeLight: View {
    let colors: [Color]

    var body: some View {
        let around = AngularGradient(colors: colors + colors.prefix(1), center: .center)
        ZStack {
            Rectangle().strokeBorder(around, lineWidth: 26).blur(radius: 24)
            Rectangle().strokeBorder(around, lineWidth: 5).blur(radius: 4)
        }
        .opacity(0.9)
    }
}

struct LockPlayer: View {
    @ObservedObject var music: MusicModel
    @ObservedObject var settings: Prefs
    let meter: MeterModel
    let topInset: CGFloat
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var moving: Bool { settings.motion && !reduceMotion }

    var body: some View {
        GeometryReader { geometry in
            let art = min(300, max(120, geometry.size.height - topInset - 370))
            ZStack {
                // The sides only have room for lyrics on a wide screen. Stage uses all of it.
                if moving, !music.lyrics.isEmpty, settings.lockLook != .words, settings.lockLook.isWide || geometry.size.width > 1100 {
                    RoamingLyrics(music: music, meter: meter, wide: settings.lockLook.isWide)
                        .padding(.top, topInset + 60)
                        .padding(.bottom, settings.lockLook.isWide ? 110 : 0)
                }
                VStack(spacing: 0) {
                    topBar
                    if settings.lockLook != .words { Spacer(minLength: 8) }
                    if let track = music.track {
                        if settings.lockLook == .words {
                            HStack {
                                Spacer()
                                cornerPlayer(track)
                            }
                            .padding(.top, 12)
                            Spacer(minLength: 8)
                        } else if settings.lockLook.isWide {
                            if settings.lockLook == .stage, music.lyrics.isEmpty || !moving { stageTitle(track) }
                            Spacer(minLength: 8)
                            stageBar(track)
                        } else {
                            HStack(spacing: 70) {
                                player(track, art: art).frame(width: 460)
                                if !moving && !music.lyrics.isEmpty && geometry.size.width > 1100 {
                                    LockLyrics(music: music).frame(width: 480, height: art + 190)
                                }
                            }
                            Spacer(minLength: 8)
                        }
                    }
                }
                .padding(.horizontal, 44)
                .padding(.top, topInset + 18)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .foregroundStyle(Color.white)
        .environment(\.colorScheme, .dark)
    }

    private func stageTitle(_ track: Track) -> some View {
        Pulse(music: music, meter: meter, amount: moving ? 0.05 : 0) {
            VStack(spacing: 8) {
                Text(track.title).font(.system(size: 76, weight: .heavy)).lineLimit(2).minimumScaleFactor(0.5)
                    .multilineTextAlignment(.center)
                Text(track.artist).font(.system(size: 28, weight: .medium)).opacity(0.75).lineLimit(1)
            }
        }
    }

    /// Sits under the clock, out of the way of the words.
    private func cornerPlayer(_ track: Track) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 11) {
                Cover(image: music.artwork, size: 46, radius: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title).font(.system(size: 14, weight: .bold)).lineLimit(1)
                    Text(track.artist).font(.system(size: 12)).opacity(0.75).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            Scrubber(music: music, duration: track.duration, tint: music.accent)
            PlayerControls(music: music)
        }
        .padding(13)
        .frame(width: 290)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.black.opacity(0.45)))
    }

    /// A slim player, so that the words get the screen.
    private func stageBar(_ track: Track) -> some View {
        HStack(spacing: 16) {
            Cover(image: music.artwork, size: 58, radius: 12)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title).font(.system(size: 16, weight: .bold)).lineLimit(1)
                Text(track.artist).font(.system(size: 13)).opacity(0.75).lineLimit(1)
            }
            .frame(width: 190, alignment: .leading)
            Scrubber(music: music, duration: track.duration, tint: music.accent)
            PlayerControls(music: music).frame(width: 160)
        }
        .padding(12)
        .frame(maxWidth: 860)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.black.opacity(0.45)))
        .padding(.bottom, 14)
    }

    private var topBar: some View {
        HStack(spacing: 14) {
            HStack(spacing: 2) {
                ForEach(LockLook.allCases, id: \.self) { look in
                    Button { settings.lockLook = look } label: {
                        Text(look.title)
                            .font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 13).padding(.vertical, 7)
                            .background(Capsule().fill(Color.white.opacity(settings.lockLook == look ? 0.24 : 0)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(Capsule().fill(Color.black.opacity(0.35)))
            Spacer()
            TimelineView(.everyMinute) { context in
                VStack(alignment: .trailing, spacing: 0) {
                    Text(context.date, format: .dateTime.hour().minute())
                        .font(.system(size: 30, weight: .semibold)).monospacedDigit()
                    Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide))
                        .font(.system(size: 13, weight: .medium)).opacity(0.75)
                }
                // The airy scenes of Words are pale, where white letters would be lost.
                .padding(.horizontal, settings.lockLook == .words ? 14 : 0)
                .padding(.vertical, settings.lockLook == .words ? 6 : 0)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.black.opacity(settings.lockLook == .words ? 0.4 : 0)))
            }
            Button(action: close) {
                Image(systemName: "xmark").font(.system(size: 13, weight: .bold))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.black.opacity(0.45)))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hide the player")
        }
    }

    private func player(_ track: Track, art: CGFloat) -> some View {
        VStack(spacing: 14) {
            Pulse(music: music, meter: meter, amount: moving ? 0.07 : 0) {
                Cover(image: music.artwork, size: art, radius: 24)
                    .shadow(color: .black.opacity(0.5), radius: 24, y: 10)
            }
            VStack(spacing: 4) {
                Text(track.title).font(.system(size: 32, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
                Text(track.artist).font(.system(size: 18)).opacity(0.75).lineLimit(1)
            }
            LockControls(music: music, duration: track.duration)
        }
    }
}

struct LockControls: View {
    @ObservedObject var music: MusicModel
    let duration: Double

    var body: some View {
        VStack(spacing: 10) {
            Scrubber(music: music, duration: duration, tint: music.accent)
            HStack(spacing: 30) {
                button("shuffle", "Shuffle", 16) { music.toggleShuffle() }
                    .foregroundStyle(music.shuffling == true ? music.accent : Color.white)
                    .opacity(music.shuffling == nil ? 0 : 1)
                    .disabled(music.shuffling == nil)
                button("backward.end.fill", "Previous", 20) { music.previous() }
                Button { music.playPause() } label: {
                    Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(width: 54, height: 54)
                        .background(Circle().fill(music.accent))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(music.isPlaying ? "Pause" : "Play")
                button("forward.end.fill", "Next", 20) { music.next() }
                // Balances the shuffle button, so play stays in the middle.
                Color.clear.frame(width: 34, height: 34)
            }
            if let volume = music.volume {
                HStack(spacing: 10) {
                    Image(systemName: "speaker.fill").font(.system(size: 11))
                    VolumeBar(value: volume, tint: music.accent) { music.setVolume($0, finished: $1) }
                        .frame(width: 190, height: 14)
                    Image(systemName: "speaker.wave.3.fill").font(.system(size: 11))
                }
                .opacity(0.9)
            }
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 15)
        .background {
            RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.black.opacity(0.42))
            RoundedRectangle(cornerRadius: 28, style: .continuous).fill(music.accent.opacity(0.08))
            RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
        }
    }

    private func button(_ symbol: String, _ name: String, _ size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size)).frame(width: 34, height: 34).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }
}

struct VolumeBar: View {
    let value: Double
    let tint: Color
    let change: (Double, Bool) -> Void

    var body: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width, 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.22)).frame(height: 5)
                Capsule().fill(tint).frame(width: width * CGFloat(value), height: 5)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { change(Double(min(max($0.location.x / width, 0), 1)), false) }
                .onEnded { change(Double(min(max($0.location.x / width, 0), 1)), true) })
        }
        .accessibilityElement()
        .accessibilityLabel("Volume")
        .accessibilityValue("\(Int(value * 100)) percent")
    }
}

struct LockLyrics: View {
    @ObservedObject var music: MusicModel

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let current = LRC.index(in: music.lyrics, at: music.position(at: context.date)) ?? -1
            let first = max(current - 1, 0)
            let last = min(first + 6, music.lyrics.count)
            VStack(alignment: .leading, spacing: 18) {
                ForEach(music.lyrics[min(first, last)..<last]) { line in
                    Button { music.seek(to: line.time) } label: {
                        Text(line.text.isEmpty ? "♪" : line.text)
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(line.id == current ? music.accent : Color.white)
                            .opacity(line.id == current ? 1 : (line.id < current ? 0.3 : 0.5))
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                            .multilineTextAlignment(.leading)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .animation(.easeOut(duration: 0.35), value: current)
        }
        .clipped()
    }
}

/// Paints the two square bottom corners of the screen black, to match the rounded top ones.
@MainActor
final class CornersController {
    private var panel: NSPanel?
    private var bag = Set<AnyCancellable>()
    private let settings: Prefs

    init(settings: Prefs) {
        self.settings = settings
        settings.$corners
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &bag)
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.update() }
            .store(in: &bag)
    }

    private func update() {
        panel?.close()
        panel = nil
        guard settings.corners, let screen = NSScreen.screens.first else { return }
        let frame = NSRect(x: screen.frame.minX, y: screen.frame.minY, width: screen.frame.width, height: 12)
        let window = IslandPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                 backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        window.contentView = NSHostingView(rootView: CornerShape().fill(Color.black).ignoresSafeArea())
        window.setFrame(frame, display: true)
        window.orderFrontRegardless()
        panel = window
    }
}

struct CornerShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + r.height, y: r.maxY), control: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        p.move(to: CGPoint(x: r.maxX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - r.height, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}
