import AppKit
import AudioToolbox
import Combine
import CoreAudio
import SwiftUI

// MARK: Listening to the sound

/// How loud the music is right now, each from 0 to 1.
struct Beat {
    var bands: [Double]
    /// Drum hits so far, and how hard the last one was. Nil when Refrain can't hear the music.
    var hits: Int?
    var hitPower: Double = 0
    /// 42 parts from bass to treble, for the neon equalizer. Empty when only the rough bands are known.
    var spectrum: [Double] = []
    var bass: Double { (bands[0] + bands[1] + bands[2]) / 3 }
    var middle: Double { (bands[4] + bands[5] + bands[6] + bands[7]) / 4 }
    var treble: Double { (bands[9] + bands[10] + bands[11]) / 3 }

    static let still = Beat(bands: [Double](repeating: 0, count: 12))

    /// A calm made-up pulse, for when macOS doesn't let Refrain hear the music.
    static func imagined(at time: Double) -> Beat {
        Beat(bands: (0..<12).map { band in
            let speed = 1.6 + Double(band) * 0.37
            let wave = (sin(time * speed + Double(band) * 1.9) + sin(time * speed * 0.61 + Double(band))) / 4 + 0.5
            return wave * wave * 0.8
        })
    }
}

private final class MeterTap {
    let output: String
    private let meter: OpaquePointer
    private let parts: TapDevice

    init?(output: String) {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.uuid = UUID()
        description.isPrivate = true
        description.muteBehavior = .unmuted      // only listens, the music plays on as normal
        guard let parts = makeTapDevice(description, output: output, name: "Refrain Meter") else { return nil }
        guard let made = perch_meter_create(parts.rate) else { removeTapDevice(parts); return nil }
        guard perch_meter_start(made, parts.device) == 0 else {
            perch_meter_destroy(made)
            removeTapDevice(parts)
            return nil
        }
        self.output = output
        meter = made
        self.parts = parts
    }

    var beat: Beat? {
        guard perch_meter_peak(meter) > 0 else { return nil }
        return Beat(bands: (0..<12).map { Double(perch_meter_level(meter, Int32($0))) },
                    hits: Int(perch_meter_hits(meter)), hitPower: Double(perch_meter_hit_power(meter)),
                    spectrum: (0..<Int32(PERCH_SPECTRUM_BANDS)).map { Double(perch_meter_spectrum(meter, $0)) })
    }

    deinit {
        perch_meter_destroy(meter)
        removeTapDevice(parts)
    }
}

/// Runs only while the lock screen player is showing.
@MainActor
final class MeterModel {
    /// The laid-out lyrics of the Words look, kept here so that every display shares them.
    let wall = WordWall()
    private var tap: MeterTap?
    private var watch: AnyCancellable?

    func start() {
        guard watch == nil else { return }
        connect()
        watch = Timer.publish(every: 3, on: .main, in: .common).autoconnect()
            .sink { [weak self] _ in self?.connect() }
    }

    func stop() {
        watch = nil
        tap = nil
    }

    /// Starts again when the sound moves to other speakers or headphones.
    private func connect() {
        guard let output = defaultOutputName(), tap?.output != output else { return }
        tap = nil
        tap = MeterTap(output: output)
    }

    func beat(at date: Date, playing: Bool) -> Beat {
        guard playing else { return .still }
        return tap?.beat ?? .imagined(at: date.timeIntervalSinceReferenceDate)
    }
}

// MARK: Shapes

/// The same numbers always give the same answer, so nothing jumps between frames.
func chance(_ a: Int, _ b: Int) -> Double {
    let value = sin(Double(a) * 127.1 + Double(b) * 311.7) * 43758.5453
    return value - value.rounded(.down)
}

/// Drifting light, waves around the edge that follow the sound, and sparks that rise with the treble.
struct MusicShapes: View {
    @ObservedObject var music: MusicModel
    let meter: MeterModel

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !music.isPlaying)) { context in
            let beat = meter.beat(at: context.date, playing: music.isPlaying)
            let time = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 100_000)
            let colors = music.palette
            Canvas { canvas, size in
                canvas.blendMode = .plusLighter
                Self.lights(canvas, size, time, beat, colors)
                Self.ribbons(canvas, size, time, beat, colors)
                Self.sparks(canvas, size, time, beat, colors)
            }
        }
    }

    nonisolated private static func lights(_ canvas: GraphicsContext, _ size: CGSize, _ time: Double, _ beat: Beat, _ colors: [Color]) {
        for index in 0..<5 {
            let number = Double(index)
            let across: Double = sin(time * (0.11 + number * 0.017) + number * 1.7)
            let down: Double = cos(time * (0.09 + number * 0.021) + number * 2.2)
            let x: CGFloat = size.width * CGFloat(0.5 + 0.46 * across)
            let y: CGFloat = size.height * CGFloat(0.38 + 0.3 * down)
            let strength: Double = index % 2 == 0 ? beat.bass : beat.middle
            let radius: CGFloat = size.width * CGFloat(0.13 + 0.09 * strength)
            let color = colors[index % colors.count]
            let gradient = Gradient(colors: [color.opacity(0.14 + 0.26 * strength), color.opacity(0)])
            let box = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            canvas.fill(Path(ellipseIn: box),
                        with: .radialGradient(gradient, center: CGPoint(x: x, y: y), startRadius: 0, endRadius: radius))
        }
    }

    /// Waves that run all the way around the screen and swell inwards from its edges.
    nonisolated static func ribbons(_ canvas: GraphicsContext, _ size: CGSize, _ time: Double, _ beat: Beat, _ colors: [Color]) {
        let steps = 300
        for layer in 0..<3 {
            let number = Double(layer)
            let cycles: Double = 14 + number * 5          // whole numbers, so the ends meet
            let speed: Double = (1.6 + number * 0.5) * (layer == 1 ? -1 : 1)
            let depth: Double = 1 - number * 0.2
            var path = Path()
            for step in 0..<steps {
                let part: Double = Double(step) / Double(steps)
                // Bass to treble and back again, twice around the screen.
                let fold: Double = abs((part * 4).truncatingRemainder(dividingBy: 2) - 1) * 10.99
                let low = Int(fold)
                let mix: Double = fold - Double(low)
                let here: Double = beat.bands[low]
                let after: Double = beat.bands[min(low + 1, 11)]
                let level: Double = here + (after - here) * mix
                let wave: Double = sin(part * cycles * 2 * Double.pi + time * speed + number * 2.1)
                let reach: Double = (5 + level * 40) * depth
                let inset: Double = 4 + (wave + 1) / 2 * reach
                let spot = edge(part, size)
                let point = CGPoint(x: spot.point.x + spot.inward.dx * CGFloat(inset),
                                    y: spot.point.y + spot.inward.dy * CGFloat(inset))
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
            let color = colors[layer % colors.count]
            var rim = Path(CGRect(origin: .zero, size: size))
            rim.addPath(path)
            canvas.fill(rim, with: .color(color.opacity(0.2)), style: FillStyle(eoFill: true))
            canvas.stroke(path, with: .color(color.opacity(0.14)), style: StrokeStyle(lineWidth: 10, lineJoin: .round))
            canvas.stroke(path, with: .color(color.opacity(0.75)), style: StrokeStyle(lineWidth: 2, lineJoin: .round))
        }
    }

    /// A place on the screen's edge, clockwise from the top middle, and the direction that points inwards.
    nonisolated private static func edge(_ part: Double, _ size: CGSize) -> (point: CGPoint, inward: CGVector) {
        let radius: CGFloat = 56
        let arc: CGFloat = radius * CGFloat.pi / 2
        let across: CGFloat = size.width - radius * 2
        let down: CGFloat = size.height - radius * 2
        var left: CGFloat = CGFloat(part) * (across * 2 + down * 2 + arc * 4)

        func corner(_ x: CGFloat, _ y: CGFloat, _ start: CGFloat) -> (point: CGPoint, inward: CGVector) {
            let angle: CGFloat = start + left / radius
            let dx: CGFloat = cos(angle)
            let dy: CGFloat = sin(angle)
            return (CGPoint(x: x + radius * dx, y: y + radius * dy), CGVector(dx: -dx, dy: -dy))
        }

        if left < across / 2 { return (CGPoint(x: size.width / 2 + left, y: 0), CGVector(dx: 0, dy: 1)) }
        left -= across / 2
        if left < arc { return corner(size.width - radius, radius, -CGFloat.pi / 2) }
        left -= arc
        if left < down { return (CGPoint(x: size.width, y: radius + left), CGVector(dx: -1, dy: 0)) }
        left -= down
        if left < arc { return corner(size.width - radius, size.height - radius, 0) }
        left -= arc
        if left < across { return (CGPoint(x: size.width - radius - left, y: size.height), CGVector(dx: 0, dy: -1)) }
        left -= across
        if left < arc { return corner(radius, size.height - radius, CGFloat.pi / 2) }
        left -= arc
        if left < down { return (CGPoint(x: 0, y: size.height - radius - left), CGVector(dx: 1, dy: 0)) }
        left -= down
        if left < arc { return corner(radius, radius, CGFloat.pi) }
        left -= arc
        return (CGPoint(x: radius + left, y: 0), CGVector(dx: 0, dy: 1))
    }

    nonisolated private static func sparks(_ canvas: GraphicsContext, _ size: CGSize, _ time: Double, _ beat: Beat, _ colors: [Color]) {
        for index in 0..<46 {
            let life: Double = 7 + chance(index, 1) * 8
            let turn: Double = time / life + chance(index, 2)
            let age: Double = turn - turn.rounded(.down)
            let round = Int(turn) % 1000
            let sway: Double = sin(age * 6 + Double(index)) * 0.02
            let x: Double = chance(index, round + 3) + sway
            let y: Double = 0.8 - age * 0.8
            let fade: Double = sin(age * Double.pi)
            let small: Double = 1 + chance(index, 4) * 2.4
            let radius = CGFloat(small * (1 + beat.treble * 1.3))
            let glow: Double = fade * (0.25 + beat.treble * 0.75)
            let center = CGPoint(x: size.width * CGFloat(x), y: size.height * CGFloat(y))
            let box = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            canvas.fill(Path(ellipseIn: box), with: .color(colors[index % colors.count].opacity(glow)))
        }
    }
}

/// Moves whatever is inside it a little with the bass.
struct Pulse<Content: View>: View {
    @ObservedObject var music: MusicModel
    let meter: MeterModel
    let amount: Double
    let dims: Bool
    let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(music: MusicModel, meter: MeterModel, amount: Double, dims: Bool = false, @ViewBuilder content: () -> Content) {
        self.music = music
        self.meter = meter
        self.amount = amount
        self.dims = dims
        self.content = content()
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !music.isPlaying || reduceMotion)) { context in
            let bass = reduceMotion ? 0 : meter.beat(at: context.date, playing: music.isPlaying).bass
            content
                .scaleEffect(CGFloat(1 + amount * bass))
                .opacity(dims ? 0.45 + 0.55 * bass : 1)
        }
    }
}

// MARK: Lyrics

/// Lays words out in lines, each line centred, like a paragraph.
struct WordFlow: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat

    private func lines(_ width: CGFloat, _ subviews: Subviews) -> [(items: [(index: Int, size: CGSize)], width: CGFloat, height: CGFloat)] {
        var result: [(items: [(index: Int, size: CGSize)], width: CGFloat, height: CGFloat)] = []
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil))
            if let last = result.last, last.width + spacing + size.width <= width {
                result[result.count - 1].items.append((index, size))
                result[result.count - 1].width += spacing + size.width
                result[result.count - 1].height = max(last.height, size.height)
            } else {
                result.append((items: [(index, size)], width: size.width, height: size.height))
            }
        }
        return result
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = lines(proposal.width ?? 600, subviews)
        var stacked: CGFloat = 0
        var widest: CGFloat = 0
        for row in rows {
            stacked += row.height
            widest = max(widest, row.width)
        }
        let gaps: CGFloat = CGFloat(max(rows.count - 1, 0))
        let height: CGFloat = stacked + lineSpacing * gaps
        return CGSize(width: widest, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in lines(max(bounds.width, proposal.width ?? 0) + 0.5, subviews) {
            var x = bounds.midX - row.width / 2
            for item in row.items {
                subviews[item.index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(item.size))
                x += item.size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }
}

/// Each line turns up somewhere new, word by word, then drifts off as the next one arrives.
struct RoamingLyrics: View {
    @ObservedObject var music: MusicModel
    let meter: MeterModel
    /// True uses the whole screen. False keeps to the two sides of the player.
    let wide: Bool

    /// Centres, as shares of the space. Lines that are on screen together never share a spot.
    private static let sides: [(Double, Double)] = [(0.165, 0.28), (0.835, 0.46), (0.165, 0.72), (0.835, 0.22), (0.165, 0.48), (0.835, 0.74)]
    private static let stage: [(Double, Double)] = [(0.36, 0.24), (0.62, 0.62), (0.34, 0.66), (0.66, 0.26), (0.5, 0.64), (0.42, 0.22)]

    var body: some View {
        GeometryReader { geometry in
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !music.isPlaying)) { context in
                let time = music.position()
                let current = LRC.index(in: music.lyrics, at: time) ?? -1
                let beat = meter.beat(at: context.date, playing: music.isPlaying)
                ZStack {
                    if current >= 0 {
                        ForEach(music.lyrics[max(current - 2, 0)...current]) { line in
                            floating(line, current: current, time: time, beat: beat, size: geometry.size)
                        }
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
    }

    private func ends(_ line: LyricLine) -> Double {
        line.id + 1 < music.lyrics.count ? music.lyrics[line.id + 1].time : line.time + 6
    }

    private func floating(_ line: LyricLine, current: Int, time: Double, beat: Beat, size: CGSize) -> some View {
        let end = ends(line)
        let age = time - line.time
        let isCurrent = line.id == current
        let farewell: Double = wide ? 1.1 : 2.2
        let leaving: Double = isCurrent ? 0 : min(max((time - end) / farewell, 0), 1)
        let spots = wide ? Self.stage : Self.sides
        let spot = spots[line.id % spots.count]
        let floatTime: Double = min(age, 12)
        let direction: Double = chance(line.id, 7) < 0.5 ? -1 : 1
        let speed: Double = wide ? 5 : 3
        let drift: Double = direction * floatTime * speed
        let lean: Double = wide ? 7 : 11
        let tilt: Double = (chance(line.id, 8) - 0.5) * lean + drift * 0.04
        let kick: Double = isCurrent ? beat.bass * 0.05 : 0
        let grow: Double = 1 + kick + leaving * 0.12
        let rise: Double = floatTime * 1.6 + leaving * 34
        let place = CGPoint(x: size.width * CGFloat(spot.0) + CGFloat(drift),
                            y: size.height * CGFloat(spot.1) - CGFloat(rise))

        return words(line, age: age, length: end - line.time, beat: beat)
            .frame(width: size.width * (wide ? 0.6 : 0.27))
            .contentShape(Rectangle())
            .onTapGesture { music.seek(to: line.time) }
            .scaleEffect(CGFloat(grow))
            .rotationEffect(.degrees(tilt))
            .opacity(1 - leaving)
            .blur(radius: CGFloat(leaving * 9))
            .position(place)
            .allowsHitTesting(leaving < 0.5)
    }

    private func words(_ line: LyricLine, age: Double, length: Double, beat: Beat) -> some View {
        let text = line.text.isEmpty ? "♪" : line.text
        let parts = text.split(separator: " ").map(String.init)
        // Lyrics only say when a line starts, so the words are spread over most of it.
        let share: Double = max(length, 0.5) * 0.65 / Double(max(parts.count, 1))
        let gap: Double = min(0.34, share)
        let base: CGFloat = wide ? (text.count > 45 ? 46 : 62) : (text.count > 40 ? 27 : 34)
        return WordFlow(spacing: base * 0.26, lineSpacing: base * 0.1) {
            ForEach(parts.indices, id: \.self) { index in
                word(parts[index], seed: line.id * 31 + index, size: base, age: age - Double(index) * gap, gap: gap)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    private func word(_ text: String, seed: Int, size: CGFloat, age: Double, gap: Double) -> some View {
        let shown: Double = min(max(age / 0.45, 0), 1)
        let left = 1 - shown
        let landed: Double = 1 - left * left * left                              // slows down as it arrives
        let zoom: Double = 0.5 + 0.5 * landed + sin(shown * Double.pi) * 0.16
        let angle: Double = chance(seed, 5) * 2 * Double.pi
        let travel: Double = (1 - landed) * 60
        let fresh: Double = shown > 0 ? min(max(1 - (age - gap) / 0.5, 0), 1) : 0   // the newest word glows
        return ZStack {
            Text(text).foregroundStyle(Color.white)
            Text(text).foregroundStyle(music.accent).opacity(fresh)
        }
        .font(.system(size: size, weight: .heavy))
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .shadow(color: .black.opacity(0.55), radius: 8, y: 2)
        .scaleEffect(CGFloat(zoom))
        .offset(x: CGFloat(cos(angle) * travel), y: CGFloat(sin(angle) * travel))
        .opacity(shown)
    }
}
