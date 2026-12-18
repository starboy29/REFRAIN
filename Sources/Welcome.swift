import AppKit
import SwiftUI

/// Opens a pane of System Settings, Privacy and Security.
enum Privacy {
    static func open(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}

/// A short set-up, one step at a time. Shown the first time Refrain opens, and whenever the hand icon is chosen.
struct WelcomeTab: View {
    @ObservedObject var state: IslandState
    @ObservedObject var settings: Prefs
    let weather: WeatherModel

    private struct Page {
        let symbol: String
        let title: String
        let text: String
        let colors: [Color]
    }

    private static let pages: [Page] = [
        Page(symbol: "music.quote", title: "Welcome to Refrain",
             text: "Music, lyrics and a few small extras, right in your notch. Setting up takes a minute, and every step can be skipped.",
             colors: [Color(red: 1.0, green: 0.62, blue: 0.25), Color(red: 0.95, green: 0.25, blue: 0.45)]),
        Page(symbol: "music.note", title: "Control your music",
             text: "Play a song in Spotify or Apple Music. When macOS asks, choose OK. Browsers and other players need nothing.",
             colors: [Color(red: 0.25, green: 0.85, blue: 0.55), Color(red: 0.05, green: 0.55, blue: 0.65)]),
        Page(symbol: "waveform", title: "Let it hear the sound",
             text: "The equaliser and the lock screen move with what you hear. Nothing is recorded, and macOS asks once.",
             colors: [Color(red: 0.35, green: 0.55, blue: 1.0), Color(red: 0.6, green: 0.3, blue: 0.9)]),
        Page(symbol: "cloud.sun.fill", title: "Weather, if you like",
             text: "Type your city to see the temperature in the notch. Leave it empty to skip.",
             colors: [Color(red: 0.3, green: 0.8, blue: 1.0), Color(red: 0.15, green: 0.4, blue: 0.9)]),
        Page(symbol: "lock.fill", title: "Try the lock screen",
             text: "Play a song, then lock your Mac. The cover, the lyrics and the controls fill the screen. The gear has everything else.",
             colors: [Color(red: 0.95, green: 0.4, blue: 0.7), Color(red: 0.5, green: 0.25, blue: 0.85)]),
    ]

    private var last: Int { Self.pages.count - 1 }
    private var step: Int { min(max(state.welcomeStep, 0), last) }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 22) {
                tile(Self.pages[step])
                VStack(alignment: .leading, spacing: 7) {
                    Text(Self.pages[step].title).font(.system(size: 20, weight: .semibold))
                    Text(Self.pages[step].text).font(.system(size: 12)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    extra
                }
                Spacer(minLength: 0)
            }
            .id(step)
            .transition(.opacity)
            .frame(maxHeight: .infinity)
            footer
        }
        .animation(.easeInOut(duration: 0.2), value: state.welcomeStep)
    }

    @ViewBuilder
    private var extra: some View {
        switch step {
        case 1:
            Button("Open Automation settings") { Privacy.open("Privacy_Automation") }.controlSize(.small)
        case 2:
            Button("Open Sound settings") { Privacy.open("Privacy_AudioCapture") }.controlSize(.small)
        case 3:
            HStack(spacing: 8) {
                TextField("City", text: $settings.city)
                    .textFieldStyle(.roundedBorder).frame(width: 170).controlSize(.small)
                    .onSubmit { saveCity() }
                Button("Save") { saveCity() }.controlSize(.small)
            }
        default:
            EmptyView()
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            ForEach(0..<Self.pages.count, id: \.self) { index in
                Capsule()
                    .fill(index == step ? Color.primary : Color.primary.opacity(0.22))
                    .frame(width: index == step ? 16 : 6, height: 6)
            }
            Spacer()
            if step < last {
                Button("Skip", action: finish).buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(.secondary)
                    .padding(.trailing, 6)
            }
            if step > 0 {
                Button("Back") { state.welcomeStep = step - 1 }.controlSize(.small)
            }
            Button(step == last ? "Done" : (step == 0 ? "Get started" : "Continue")) { advance() }
                .buttonStyle(.borderedProminent).controlSize(.small)
        }
    }

    @ViewBuilder
    private func tile(_ page: Page) -> some View {
        if step == 0 {
            logo
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: page.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: page.symbol).font(.system(size: 40, weight: .medium)).foregroundStyle(.white)
            }
            .frame(width: 92, height: 92)
            .shadow(color: page.colors[0].opacity(0.45), radius: 12, y: 5)
        }
    }

    /// The app icon: the musical repeat sign, drawn to match Refrain.icns.
    private var logo: some View {
        let cream = Color(red: 0.957, green: 0.937, blue: 0.902)
        let coral = Color(red: 1.0, green: 0.478, blue: 0.349)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(red: 0.086, green: 0.094, blue: 0.114))
            RoundedRectangle(cornerRadius: 1.7).fill(cream).frame(width: 6.9, height: 49.7).offset(x: 30.4, y: 21.2)
            RoundedRectangle(cornerRadius: 1.4).fill(cream).frame(width: 2.9, height: 49.7).offset(x: 42.3, y: 21.2)
            Circle().fill(coral).frame(width: 10, height: 10).offset(x: 52, y: 32.7)
            Circle().fill(coral).frame(width: 10, height: 10).offset(x: 52, y: 49.3)
        }
        .frame(width: 92, height: 92)
        .shadow(color: Color.black.opacity(0.3), radius: 12, y: 5)
    }

    private func advance() {
        if step == 3 { saveCity() }
        if step == last { finish() } else { state.welcomeStep = step + 1 }
    }

    private func finish() {
        settings.welcomed = true
        state.welcomeStep = 0
        state.tab = .music
    }

    private func saveCity() {
        settings.city = settings.city.trimmingCharacters(in: .whitespaces)
        weather.refresh()
    }
}
