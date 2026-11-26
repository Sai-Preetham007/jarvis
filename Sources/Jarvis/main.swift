import AppKit
import Combine
import SwiftUI
import JarvisCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let settings = AppSettings()
    private lazy var controller = DictationController(settings: settings)
    private var statusItem: NSStatusItem!
    private var overlay: OverlayPanel!
    private var settingsWindow: NSWindow?
    private var welcomeWindow: OnboardingWindow?
    private var toggleItem: NSMenuItem!
    private var bag = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            if CommandLine.arguments.contains("--fresh") { controller.hideVoiceProfileForSnapshot() }
            Snapshots.run(into: URL(fileURLWithPath: CommandLine.arguments[i + 1]), settings: settings, controller: controller)
            exit(0)
        }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        overlay = OverlayPanel(controller: controller)
        buildMenu()
        render(.idle)

        controller.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.render($0) }
            .store(in: &bag)

        NotificationCenter.default.addObserver(forName: .jarvisNeedsPermissions, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.welcomeWindow?.isVisible == true { return }
                self.openSettings(tab: .permissions)
            }
        }
        NotificationCenter.default.addObserver(forName: .jarvisShowWelcome, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.showWelcome() }
        }

        if !settings.onboardingDone {
            // First launch for this Mac user: the welcome guide explains Jarvis, asks for
            // permissions and records *their* voice. Nothing is preset for anyone.
            controller.warmUp()
            showWelcome()
        } else if Permissions.allGranted {
            controller.warmUp()
        } else {
            Task {
                await Permissions.requestAll()
                controller.restartHotkeyMonitor()
                openSettings(tab: .permissions)
                controller.warmUp()
            }
        }
    }

    private func buildMenu() {
        let menu = NSMenu()
        menu.delegate = self
        let header = NSMenuItem(title: "Jarvis", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        toggleItem = NSMenuItem(title: "Start Dictation", action: #selector(toggle), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)
        menu.addItem(.separator())
        let s = NSMenuItem(title: "Settings…", action: #selector(openSettingsFromMenu), keyEquivalent: ",")
        s.target = self
        menu.addItem(s)
        let w = NSMenuItem(title: "Welcome Guide…", action: #selector(showWelcome), keyEquivalent: "")
        w.target = self
        menu.addItem(w)
        let a = NSMenuItem(title: "About Jarvis", action: #selector(openAbout), keyEquivalent: "")
        a.target = self
        menu.addItem(a)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Jarvis", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        controller.restartHotkeyMonitor()
        let hint = controller.hotkeyActive
            ? "Hold \(settings.hotkey.title) to talk · tap to toggle" + (settings.wakeWord ? " · or say “Hey Jarvis”" : "")
            : "⚠️ Hotkey inactive: grant Accessibility in Settings…"
        menu.items.first?.title = controller.status.isEmpty ? hint : controller.status
    }

    private func render(_ state: DictationController.State) {
        // Use the `state` passed in: @Published fires before the property changes.
        let active = state == .starting || state == .listening || state == .finishing
        let symbol = active ? "mic.fill" : (state == .armed ? "waveform" : "mic")
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Jarvis")
        if active {
            let config = NSImage.SymbolConfiguration(paletteColors: [.systemRed])
            statusItem.button?.image = image?.withSymbolConfiguration(config)
        } else {
            image?.isTemplate = true
            statusItem.button?.image = image
        }
        toggleItem?.title = active ? "Stop Dictation" : "Start Dictation"

        if active && settings.showOverlay {
            if !overlay.isVisible { overlay.showAtBottomCenter() }
        } else {
            overlay.orderOut(nil)
        }
    }

    @objc private func toggle() { controller.toggleFromMenu() }

    @objc private func openSettingsFromMenu() { openSettings(tab: .general) }
    @objc private func openAbout() { openSettings(tab: .about) }

    func openSettings(tab: SettingsView.Tab) {
        // Rebuilt each time so it opens on the requested tab.
        let host = NSHostingController(rootView: SettingsView(settings: settings, controller: controller, tab: tab))
        if let w = settingsWindow {
            w.contentViewController = host
        } else {
            let w = NSWindow(contentViewController: host)
            w.title = "Jarvis Settings"
            w.styleMask = [.titled, .closable]
            w.isReleasedWhenClosed = false
            w.center()
            settingsWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc func showWelcome() {
        if welcomeWindow == nil {
            let w = OnboardingWindow(settings: settings, controller: controller) { [weak self] in
                self?.welcomeWindow?.close()
            }
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    // Closing the guide early counts as done: it's always in the menu.
                    self?.settings.onboardingDone = true
                    self?.welcomeWindow = nil
                }
            }
            w.center()
            welcomeWindow = w
        }
        settingsWindow?.close()
        NSApp.activate(ignoringOtherApps: true)
        welcomeWindow?.makeKeyAndOrderFront(nil)
    }
}

// Debug mode: `Jarvis --voice-score enroll1.aiff,enroll2.aiff test1.aiff test2.aiff …`
// builds a voiceprint from the enroll clips and prints how closely each test clip matches.
if let i = CommandLine.arguments.firstIndex(of: "--voice-score"), i + 2 < CommandLine.arguments.count {
    guard let embedder = SpeakerEmbedder.shared else { print("ERROR: voice model not loaded"); exit(1) }
    func emb(_ path: String) -> [Float]? {
        guard let s = try? AudioFileReader.samples(URL(fileURLWithPath: path)) else { return nil }
        return embedder.embed(VoiceMatch.trimSilence(s, sampleRate: 16_000), sampleRate: 16_000)
    }
    let enroll = CommandLine.arguments[i + 1].split(separator: ",").compactMap { emb(String($0)) }
    let profile = VoiceProfile(embeddings: enroll)
    print("enrolled \(enroll.count) clips, dim \(embedder.dimension)")
    for path in CommandLine.arguments[(i + 2)...] {
        let t0 = Date()
        if let e = emb(path) {
            print(String(format: "%.3f  %@  (%.0f ms)", profile.score(e), (path as NSString).lastPathComponent, Date().timeIntervalSince(t0) * 1000))
        }
    }
    exit(0)
}

// Debug mode: `Jarvis --transcribe-file speech.aiff [--enroll a.aiff,b.aiff]` streams a
// recording through the same on-device engine and prints interim (~) and final (✓)
// results as they arrive. With --enroll, the first "Hey Jarvis" is also checked
// against a voiceprint made from those clips, exactly as the app does.
if let i = CommandLine.arguments.firstIndex(of: "--transcribe-file"), i + 1 < CommandLine.arguments.count {
    let url = URL(fileURLWithPath: CommandLine.arguments[i + 1])
    let localeID = CommandLine.arguments.firstIndex(of: "--locale").map { CommandLine.arguments[$0 + 1] } ?? "en_US"
    let engine = SpeechEngine()
    var transcript = Transcript()
    let t0 = Date()
    var profile: VoiceProfile?
    if let e = CommandLine.arguments.firstIndex(of: "--enroll"), e + 1 < CommandLine.arguments.count,
       let embedder = SpeakerEmbedder.shared {
        profile = VoiceProfile(embeddings: CommandLine.arguments[e + 1].split(separator: ",").compactMap {
            guard let s = try? AudioFileReader.samples(URL(fileURLWithPath: String($0))) else { return nil }
            return embedder.embed(VoiceMatch.trimSilence(s, sampleRate: 16_000), sampleRate: 16_000)
        })
    }
    var checked = false
    engine.onResult = { text, isFinal, words in
        transcript.apply(text, isFinal: isFinal)
        if CommandLine.arguments.contains("--words") {
            print("   words:", words.map { String(format: "[%@ %.2f-%.2f]", $0.text, $0.start, $0.end) }.joined(separator: " "))
        }
        if let profile, !checked, WakePhrase.contains(transcript.text) {
            checked = true
            let range = WakePhrase.timeRange(in: words).map { String(format: "%.2f–%.2fs", $0.start, $0.end) } ?? "no timing"
            let verdict = VoiceGate.check(ring: engine.recentAudio, words: words, profile: profile,
                                          threshold: VoiceStrictness.balanced.threshold)
            print("VOICE: wake audio \(range) → \(verdict)")
        }
        var line = String(format: "%5.2fs %@ %@", Date().timeIntervalSince(t0), isFinal ? "✓" : "~", transcript.text)
        if let typed = WakePhrase.textAfterWake(in: transcript.text) { line += "   ⟶ Hey Jarvis would type: “\(typed)”" }
        print(line)
    }
    Task {
        do {
            try await engine.start(locale: Locale(identifier: localeID), source: .file(url))
            try await Task.sleep(for: .seconds(FileFeeder.duration(url) + 0.5))
            await engine.stop()
            print("FINAL: \(transcript.text)")
            exit(0)
        } catch {
            print("ERROR: \(error.localizedDescription) (\(error))")
            exit(1)
        }
    }
    RunLoop.main.run()
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory) // menu-bar only, no Dock icon
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
