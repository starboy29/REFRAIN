import AppKit
import Combine
import ServiceManagement

@main
enum PerchMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let models = Models()
    private var settings: Prefs { models.settings }
    private var island: IslandController?
    private var lockScreen: LockScreenController?
    private var corners: CornersController?
    private var updating = false
    /// Sits next to the app when you built it yourself.
    private let buildScript = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("build.sh")
    private var statusItem: NSStatusItem?
    private var menuRequest: AnyCancellable?
    private var updateRequest: AnyCancellable?

    func applicationDidFinishLaunching(_ notification: Notification) {
        island = IslandController(models: models)
        lockScreen = LockScreenController(models: models)
        corners = CornersController(settings: settings)

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Self.menuIcon()
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        item.menu = menu
        statusItem = item
        // The bird can end up hidden behind the notch, so the gear in the island opens the same menu.
        menuRequest = NotificationCenter.default.publisher(for: .perchMenu)
            .receive(on: DispatchQueue.main)
            .sink { _ in menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil) }
        updateRequest = NotificationCenter.default.publisher(for: .perchUpdate)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                if UpdateModel.fromSource { self?.update() } else { self?.updateFromGitHub() }
            }
    }

    /// The repeat sign, drawn here so that it follows the menu bar's light and dark colours.
    private static func menuIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 4.2, y: 3, width: 2.8, height: 12), xRadius: 0.7, yRadius: 0.7).fill()
            NSBezierPath(roundedRect: NSRect(x: 8.4, y: 3, width: 1.2, height: 12), xRadius: 0.6, yRadius: 0.6).fill()
            NSBezierPath(ovalIn: NSRect(x: 11.6, y: 10, width: 2.8, height: 2.8)).fill()
            NSBezierPath(ovalIn: NSRect(x: 11.6, y: 5.2, width: 2.8, height: 2.8)).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Refrain"
        return image
    }

    func applicationWillTerminate(_ notification: Notification) {
        models.sound.stopAll()
        models.meter.stop()
    }

    // The menu is rebuilt each time it opens, so the ticks are always right.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let looks = NSMenu()
        for look in Look.allCases {
            let item = add(look.title, #selector(pickLook(_:)), to: looks, on: settings.look == look)
            item.representedObject = look.rawValue
        }
        let lookItem = NSMenuItem(title: "Look", action: nil, keyEquivalent: "")
        lookItem.submenu = looks
        menu.addItem(lookItem)

        add("Synced lyrics", #selector(toggleLyrics), to: menu, on: settings.lyrics)
        add("Player on lock screen", #selector(toggleLock), to: menu, on: settings.lockPlayer)
        add("Lock screen moves with music", #selector(toggleMotion), to: menu, on: settings.motion)
        add("Preview lock screen", #selector(previewLock), to: menu).isEnabled = models.music.track != nil
        add("Coding assistants", #selector(toggleAgents), to: menu, on: settings.agents)
        add("Weather", #selector(toggleWeather), to: menu, on: settings.weather)
        add(settings.city.isEmpty ? "Set weather city…" : "Weather city: \(settings.city)…", #selector(pickCity), to: menu)
        add("Rounded bottom corners", #selector(toggleCorners), to: menu, on: settings.corners)
        add("Trackpad haptics", #selector(toggleHaptics), to: menu, on: settings.haptics)
        add("Launch at login", #selector(toggleLogin), to: menu, on: SMAppService.mainApp.status == .enabled)
        menu.addItem(.separator())
        add("Show welcome again", #selector(showWelcome), to: menu)
        add("Allow music control…", #selector(openAutomation), to: menu)
        add("Allow sound access…", #selector(openAudio), to: menu)
        add("Allow Focus status…", #selector(openDisk), to: menu)
        menu.addItem(.separator())
        if UpdateModel.fromSource {
            add(updating ? "Updating…" : updateTitle, #selector(update), to: menu).isEnabled = !updating
        } else {
            models.updates.check()
            let found = models.updates.release
            add(updating ? "Updating…" : found.map { "Update Refrain to \($0.version)" } ?? "Check for updates",
                #selector(updateFromGitHub), to: menu).isEnabled = !updating
            add("Check for updates by itself", #selector(toggleUpdateCheck), to: menu, on: settings.updateCheck)
        }
        add("Quit Refrain", #selector(quit), to: menu)
    }

    @discardableResult
    private func add(_ title: String, _ action: Selector, to menu: NSMenu, on: Bool = false) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = on ? .on : .off
        menu.addItem(item)
        return item
    }

    private var updateTitle: String {
        models.updates.check()
        switch models.updates.state {
        case .current: return "Update Refrain"
        case .waiting: return "Update Refrain (new version ready)"
        case .failed: return "Update Refrain (last try failed)"
        }
    }

    @objc private func pickLook(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let look = Look(rawValue: raw) {
            settings.look = look
        }
    }
    @objc private func toggleLyrics() {
        settings.lyrics.toggle()
        models.music.lyricsSettingChanged()
    }
    @objc private func toggleHaptics() { settings.haptics.toggle() }
    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't change launch at login"
            alert.informativeText = "Move Refrain to Applications and try again. \(error.localizedDescription)"
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }
    @objc private func toggleMotion() { settings.motion.toggle() }
    @objc private func previewLock() { lockScreen?.preview() }
    @objc private func toggleLock() { settings.lockPlayer.toggle() }
    @objc private func toggleCorners() { settings.corners.toggle() }
    @objc private func toggleAgents() {
        settings.agents.toggle()
        models.agents.refresh()
    }
    @objc private func toggleWeather() {
        settings.weather.toggle()
        models.weather.refresh()
    }
    @objc private func pickCity() {
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.stringValue = settings.city
        let alert = NSAlert()
        alert.messageText = "Weather city"
        alert.accessoryView = field
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        settings.city = field.stringValue.trimmingCharacters(in: .whitespaces)
        models.weather.refresh()
    }
    @objc private func openAutomation() { Privacy.open("Privacy_Automation") }
    @objc private func openAudio() { Privacy.open("Privacy_AudioCapture") }
    @objc private func openDisk() { Privacy.open("Privacy_AllFiles") }
    @objc private func toggleUpdateCheck() { settings.updateCheck.toggle() }
    @objc private func showWelcome() {
        island?.showWelcome()
        island?.show(Banner(symbol: "hand.wave", text: "Welcome is ready", detail: "Open the notch", color: .white))
    }

    /// For copies downloaded from GitHub. The first press looks for a new version, and the next one installs it.
    @objc private func updateFromGitHub() {
        guard !updating else { return }
        updating = true
        Task {
            if models.updates.release == nil {
                await models.updates.lookupNow()
                if let found = models.updates.release {
                    island?.show(Banner(symbol: "arrow.down.circle", text: "Version \(found.version) is ready",
                                        detail: "Choose Update Refrain in the menu", color: .white))
                } else {
                    island?.show(Banner(symbol: "checkmark.circle", text: "Up to date",
                                        detail: "Version \(UpdateModel.current)", color: .white))
                }
                updating = false
                return
            }
            let clock = showUpdating()
            let reason = await models.updates.install()
            clock.cancel()
            if let reason {
                island?.show(Banner(symbol: "exclamationmark.triangle.fill", text: "Update failed", detail: reason, color: .orange))
            } else {
                island?.hideBanner()
            }
            updating = false
        }
    }
    /// Keeps "Updating" on the closed notch, with a clock that runs, until the returned task is cancelled.
    private func showUpdating() -> Task<Void, Never> {
        let started = Date()
        return Task { [weak self] in
            while !Task.isCancelled {
                let seconds: Int = Int(Date().timeIntervalSince(started))
                let clock: String = String(format: "%d:%02d", seconds / 60, seconds % 60)
                self?.island?.show(Banner(symbol: "arrow.triangle.2.circlepath", text: "Updating", detail: clock,
                                          color: .white, sticky: true))
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    /// Builds from the files next to the app. The script closes this copy and opens the new one when it succeeds.
    @objc private func update() {
        guard !updating else { return }
        updating = true
        let clock = showUpdating()
        models.updates.setBuilding(true)
        let script = buildScript.path
        Task {
            let worked = await Self.runBuild(script)
            clock.cancel()
            updating = false
            models.updates.setBuilding(false)
            models.updates.check()
            if !worked {
                island?.show(Banner(symbol: "exclamationmark.triangle.fill", text: "Update failed", detail: "See build.log", color: .orange))
            } else {
                island?.hideBanner()
            }
        }
    }

    /// Output goes to build.log only, because this app is closed before the script ends.
    nonisolated private static func runBuild(_ script: String) async -> Bool {
        await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = [script, "--open"]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { done.resume(returning: $0.terminationStatus == 0) }
            do { try process.run() } catch { done.resume(returning: false) }
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
