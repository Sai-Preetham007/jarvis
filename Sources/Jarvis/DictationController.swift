import AppKit
import JarvisCore

/// The heart of Jarvis: hotkey → microphone → streaming recognizer → typed text.
@MainActor
final class DictationController: ObservableObject {
    enum State: Equatable { case idle, starting, listening, finishing }

    @Published private(set) var state: State = .idle
    @Published private(set) var transcript = Transcript()
    @Published private(set) var level: Float = 0
    @Published var status: String = ""

    let settings: AppSettings
    private let engine = SpeechEngine()
    private let injector = TextInjector()
    private let hotkey = HotkeyMonitor()
    private var gesture = HotkeyGesture()
    private var stopRequested = false
    private var cancelRequested = false

    init(settings: AppSettings) {
        self.settings = settings

        engine.onResult = { [weak self] text, isFinal in self?.handle(text: text, isFinal: isFinal) }
        engine.onLevel = { [weak self] l in self?.level = l }

        hotkey.choice = settings.hotkey
        // The event tap delivers on the main run loop.
        hotkey.onDown = { [weak self] in MainActor.assumeIsolated { self?.apply(self?.gesture.keyDown(at: Self.now)) } }
        hotkey.onUp = { [weak self] in MainActor.assumeIsolated { self?.apply(self?.gesture.keyUp(at: Self.now)) } }
        hotkey.onOtherKey = { [weak self] in MainActor.assumeIsolated { self?.apply(self?.gesture.otherKeyPressed()) } }
        restartHotkeyMonitor()

        // Keep retrying until permission is granted, and re-enable the tap if macOS
        // ever disables it. The hotkey comes alive without a relaunch.
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.restartHotkeyMonitor() }
        }
    }

    var isActive: Bool { state != .idle }

    /// Whether the global hotkey is currently being received.
    @Published private(set) var hotkeyActive = false

    func setHotkey(_ choice: HotkeyChoice) {
        hotkey.choice = choice
        gesture = HotkeyGesture()
    }

    /// Attach the keyboard tap if it isn't already (no-op when it's running).
    func restartHotkeyMonitor() {
        let active = hotkey.ensureRunning()
        if active != hotkeyActive { hotkeyActive = active }
    }

    /// Download the speech model now, so the first dictation starts instantly.
    func warmUp() {
        Task {
            do {
                _ = try await engine.prepare(locale: settings.locale) { p in
                    Task { @MainActor in self.status = String(format: "Downloading speech model… %.0f%%", p * 100) }
                }
                status = ""
            } catch {
                status = error.localizedDescription
            }
        }
    }

    // MARK: Menu actions

    func toggleFromMenu() {
        if isActive { stop() } else { start() }
        gesture.reset()
    }

    // MARK: Gesture → actions

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func apply(_ action: HotkeyGesture.Action?) {
        switch action {
        case .start?: start()
        case .stop?: stop()
        case .cancel?: cancel()
        default: break
        }
    }

    func start() {
        guard state == .idle else { return }
        guard Permissions.allGranted else {
            gesture.reset()
            Task { await Permissions.requestAll() }
            status = "Grant Microphone, Speech Recognition and Accessibility, then try again."
            NotificationCenter.default.post(name: .jarvisNeedsPermissions, object: nil)
            return
        }
        state = .starting
        stopRequested = false
        cancelRequested = false
        transcript = Transcript()
        injector.reset()
        status = ""
        sound("Tink")

        Task {
            do {
                try await engine.start(locale: settings.locale)
                state = .listening
                if cancelRequested { cancel() } else if stopRequested { stop() }
            } catch {
                status = error.localizedDescription
                state = .idle
                gesture.reset()
                sound("Basso")
            }
        }
    }

    func stop() {
        switch state {
        case .starting: stopRequested = true; return
        case .listening: break
        default: return
        }
        state = .finishing
        Task {
            await engine.stop()
            commit()
            state = .idle
            level = 0
            gesture.reset()
            sound("Pop")
        }
    }

    /// The hotkey was used as an ordinary modifier: abandon, and erase anything typed.
    private func cancel() {
        switch state {
        case .starting: cancelRequested = true; return
        case .listening: break
        default: return
        }
        cancelRequested = true // ignore any results still in flight
        state = .finishing
        Task {
            await engine.cancel()
            if settings.insertMode == .live { injector.update(to: "") }
            transcript = Transcript()
            state = .idle
            level = 0
        }
    }

    // MARK: Results

    private func handle(text: String, isFinal: Bool) {
        guard state != .idle, !cancelRequested else { return }
        transcript.apply(text, isFinal: isFinal)
        if settings.insertMode == .live {
            injector.update(to: transcript.text)
        }
    }

    private func commit() {
        let text = transcript.text
        switch settings.insertMode {
        case .live: injector.update(to: text)
        case .pasteWhenDone: injector.paste(text)
        }
    }

    private func sound(_ name: String) {
        guard settings.playSounds else { return }
        NSSound(named: NSSound.Name(name))?.play()
    }
}

extension Notification.Name {
    static let jarvisNeedsPermissions = Notification.Name("jarvisNeedsPermissions")
}
