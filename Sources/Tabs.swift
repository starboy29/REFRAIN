import AppKit
import SwiftUI

struct SoundTab: View {
    @ObservedObject var sound: SoundModel

    private var app: AudioApp? { sound.apps.first { $0.id == sound.chosen } ?? sound.apps.first }

    var body: some View {
        Group {
            if let app {
                HStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 9) {
                        Menu(app.name) {
                            ForEach(sound.apps) { item in
                                Button(item.name) { sound.chosen = item.id }
                            }
                        }
                        .fixedSize()
                        Toggle("Equaliser", isOn: Binding(get: { sound.enabled.contains(app.id) },
                                                          set: { _ in sound.toggle(app.id) }))
                            .toggleStyle(.switch).controlSize(.small)
                        Menu("Presets") {
                            ForEach(EQPreset.allCases, id: \.self) { preset in
                                Button(preset.rawValue) { sound.setGains(preset.gains, for: app.id) }
                            }
                        }
                        .fixedSize()
                        if let message = sound.message {
                            Text(message).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(4)
                        }
                    }
                    .font(.system(size: 12))
                    .frame(width: 180, alignment: .leading)
                    HStack(spacing: 0) {
                        ForEach(0..<SoundModel.bandNames.count, id: \.self) { band in
                            BandSlider(name: SoundModel.bandNames[band], value: sound.gains(for: app.id)[band]) { value in
                                var gains = sound.gains(for: app.id)
                                gains[band] = value
                                sound.setGains(gains, for: app.id)
                            }
                        }
                    }
                    .opacity(sound.enabled.contains(app.id) ? 1 : 0.45)
                }
            } else {
                Text("Play sound in an app to equalise it").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { sound.refresh() }
    }
}

struct BandSlider: View {
    let name: String
    let value: Float
    let change: (Float) -> Void
    private let range: CGFloat = 12

    var body: some View {
        VStack(spacing: 5) {
            GeometryReader { geometry in
                let height = geometry.size.height
                let travel = max(height - 12, 1)
                let y = (1 - (CGFloat(value) + range) / (range * 2)) * travel
                ZStack(alignment: .top) {
                    Capsule().fill(Color.primary.opacity(0.18)).frame(width: 4)
                    Circle().fill(Color.primary).frame(width: 12, height: 12).offset(y: y)
                }
                .frame(width: geometry.size.width, height: height)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    let part = min(max((drag.location.y - 6) / travel, 0), 1)
                    let decibels = Float((1 - part) * range * 2 - range)
                    change(abs(decibels) < 0.7 ? 0 : decibels)
                })
            }
            Text(name).font(.system(size: 10)).foregroundStyle(.secondary)
        }
        .accessibilityElement()
        .accessibilityLabel("\(name) hertz")
        .accessibilityValue("\(Int(value)) decibels")
        .accessibilityAdjustableAction { direction in
            change(min(max(value + (direction == .increment ? 1 : -1), -12), 12))
        }
    }
}

struct AgentsTab: View {
    @ObservedObject var agents: AgentModel

    var body: some View {
        if agents.sessions.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "terminal").font(.system(size: 24))
                Text("No Claude Code or Codex session in the last half hour").font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 9) {
                ForEach(agents.sessions.prefix(5)) { session in
                    HStack(spacing: 10) {
                        Image(systemName: session.status.symbol).foregroundStyle(session.status.color).frame(width: 18)
                        Text(session.project).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        Text(session.tool).font(.system(size: 11)).foregroundStyle(.secondary)
                        Spacer()
                        Text(session.status.title).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 6)
        }
    }
}

extension AgentSession.Status {
    var title: String {
        switch self {
        case .working: return "Working"
        case .waiting: return "May need you"
        case .done: return "Finished"
        }
    }
    var symbol: String {
        switch self {
        case .working: return "circle.dotted"
        case .waiting: return "hand.raised.fill"
        case .done: return "checkmark.circle.fill"
        }
    }
    var color: Color {
        switch self {
        case .working: return .blue
        case .waiting: return .orange
        case .done: return .green
        }
    }
}
