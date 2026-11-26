import AppKit
import JarvisCore

/// The heart of Jarvis: (hotkey | "Hey Jarvis") → microphone → streaming recognizer → typed text.
@MainActor
final class DictationController: ObservableObject {
    enum State: Equatable {
        case idle
        /// Mic on, listening only for "Hey Jarvis". Nothing is typed.
        case armed
        case starting
        case listening
        case finishing
    }

    /// What started the current dictation; it decides how the dictation ends.
    enum Trigger { case hotkey, voice }

    @Published private(set) var state: State = .idle
    @Published private(set) var transcript = Transcript()
    @Published private(set) var level: Float = 0
    @Published var status: String = ""
    /// Whether the global hotkey is currently being received.
    @Published private(set) var hotkeyActive = false
    /// The owner's enrolled voice ("only my voice"). nil = not set up.
    @Published private(set) var voiceProfile = VoiceProfile.load()
    /// The latest "Hey Jarvis" voice check, for Settings (e.g. "Ignored: not your voice (0.21)").
    @Published private(set) var lastVoiceCheck = ""

    let settings: AppSettings
    private let engine = SpeechEngine()
    private let injector = TextInjector()
    private let hotkey = HotkeyMonitor()
    private var gesture = HotkeyGesture()
    private var trigger: Trigger = .hotkey
    private var stopRequested = false
    private var cancelRequested = false
    private var lastSpeechAt: TimeInterval = 0
    private var dictationStartedAt: TimeInterval = 0
    private var armTask: Task<Void, Never>?
    /// Set when "Stop Jarvis" / "Thanks Jarvis" is heard: the final text to keep.
    private var stopPhraseOutput: String?
    /// Someone else said "Hey Jarvis": ignore the rest of that segment.
    private var ignoringSegment = false
    /// Wake listening is paused (the mic is being used to record the owner's voice).
    private var wakePaused = false

    /// Voice-started dictation ends after this much silence (Settings)…
    private var silenceToStop: TimeInterval { settings.silenceSeconds }
    /// …or this long if nothing at all is said after "Hey Jarvis".
    private let nothingSaidTimeout: TimeInterval = 6.0

    init(settings: AppSettings) {
        self.settings = settings

        engine.onResult = { [weak self] text, isFinal, words in self?.handle(text: text, isFinal: isFinal, words: words) }
        engine.onLevel = { [weak self] l in self?.level = l }

        hotkey.choice = settings.hotkey
        // The event tap delivers on the main run loop.
        hotkey.onDown = { [weak self] in MainActor.assumeIsolated { self?.apply(self?.gesture.keyDown(at: Self.now)) } }
        hotkey.onUp = { [weak self] in MainActor.assumeIsolated { self?.apply(self?.gesture.keyUp(at: Self.now)) } }
        hotkey.onOtherKey = { [weak self] in MainActor.assumeIsolated { self?.apply(self?.gesture.otherKeyPressed()) } }
        restartHotkeyMonitor()

        // Every 2 s: retry the hotkey tap until permission is granted, and make sure
        // "Hey Jarvis" listening is running when it should be.
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.restartHotkeyMonitor()
                self?.rearmIfNeeded()
            }
        }
        // Silence detection for voice-started dictation.
        Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkSilence() }
        }
    }

    /// True while dictating (red mic, overlay visible). Not true while just armed.
    var isActive: Bool {
        switch state {
        case .starting, .listening, .finishing: return true
        case .idle, .armed: return false
        }
    }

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
                rearmIfNeeded()
            } catch {
                status = error.localizedDescription
            }
        }
    }

    // MARK: "Hey Jarvis" wake word

    /// Turn wake listening on or off after the setting changes.
    func wakeWordSettingChanged() {
        if settings.wakeWord { rearmIfNeeded() } else { disarm() }
    }

    private func rearmIfNeeded() {
        guard settings.wakeWord, !wakePaused, state == .idle, armTask == nil, Permissions.allGranted else { return }
        state = .armed
        transcript = Transcript()
        cancelRequested = false
        ignoringSegment = false
        armTask = Task {
            do {
                try await engine.start(locale: settings.locale)
            } catch {
                status = "Hey Jarvis: \(error.localizedDescription)"
                if state == .armed { state = .idle }
            }
            armTask = nil
        }
    }

    /// Stop wake listening (frees the mic). Waits until the engine has stopped.
    private func disarm() {
        guard state == .armed else { return }
        state = .idle
        Task { await armTask?.value; await engine.cancel() }
    }

    /// Called while armed: look for the wake phrase in what's been heard.
    private func handleArmed(text: String, isFinal: Bool, words: [TimedWord]) {
        if ignoringSegment {
            // Someone else's "Hey Jarvis …": drop it all, start fresh next segment.
            if isFinal { ignoringSegment = false; transcript = Transcript() }
            return
        }
        transcript.apply(text, isFinal: isFinal)
        if WakePhrase.contains(transcript.text) {
            guard isOwnersVoice(words: words) else {
                ignoringSegment = !isFinal
                transcript = Transcript()
                return
            }
            // Switch the *same* running session into dictation. Words said right
            // after "Hey Jarvis" ("Hey Jarvis, remind me to…") are already flowing in.
            trigger = .voice
            state = .listening
            stopRequested = false
            stopPhraseOutput = nil
            injector.reset()
            dictationStartedAt = Self.now
            lastSpeechAt = Self.now
            sound("Tink")
            typeCurrent()
        } else if isFinal {
            // Throw away chatter, but keep the last words in case the phrase was
            // split across segments ("… hey" | "Jarvis …").
            let tail = WakePhrase.tail(transcript.text)
            transcript = Transcript()
            if !tail.isEmpty { transcript.apply(tail, isFinal: true) }
        }
    }

    /// "Only my voice": compare the audio of "Hey Jarvis" with the enrolled voiceprint.
    /// Always true when the lock is off or no voice has been enrolled.
    private func isOwnersVoice(words: [TimedWord]) -> Bool {
        guard settings.voiceLock, let profile = voiceProfile else { return true }
        let t0 = Date()
        let verdict = VoiceGate.check(ring: engine.recentAudio, words: words, profile: profile,
                                      threshold: settings.voiceStrictness.threshold)
        let ms = Date().timeIntervalSince(t0) * 1000
        switch verdict {
        case .owner(let s):
            lastVoiceCheck = String(format: "Last “Hey Jarvis”: your voice ✓ (match %.2f)", s)
            NSLog("Jarvis: wake accepted, voice match %.3f (%.0f ms)", s, ms)
            return true
        case .stranger(let s):
            lastVoiceCheck = String(format: "Last “Hey Jarvis”: ignored, not your voice (match %.2f)", s)
            NSLog("Jarvis: wake ignored, voice match %.3f below %.2f (%.0f ms)", s, settings.voiceStrictness.threshold, ms)
            return false
        case .unchecked(let why):
            lastVoiceCheck = "Last “Hey Jarvis”: couldn't check voice (\(why)), allowed"
            NSLog("Jarvis: wake voice check skipped: \(why)")
            return true
        }
    }

    // MARK: Voice enrollment

    /// Free the microphone from wake listening (for recording the owner's voice).
    func pauseWakeListening() async {
        wakePaused = true
        guard state == .armed else { return }
        state = .idle
        await armTask?.value
        await engine.cancel()
    }

    func resumeWakeListening() {
        wakePaused = false
        rearmIfNeeded()
    }

    /// Snapshots only (`--snapshot <dir> --fresh`): show the app the way a new user sees it,
    /// with no voice set up. Only the in-memory copy is cleared; the saved voiceprint stays on disk.
    func hideVoiceProfileForSnapshot() {
        voiceProfile = nil
        lastVoiceCheck = ""
    }

    func setVoiceProfile(_ profile: VoiceProfile?) {
        if let profile { try? profile.save() } else { VoiceProfile.delete() }
        voiceProfile = profile
        lastVoiceCheck = ""
    }

    private func checkSilence() {
        guard state == .listening, trigger == .voice else { return }
        let said = !output().isEmpty
        let now = Self.now
        if said, now - lastSpeechAt > silenceToStop { stop() }
        else if !said, now - dictationStartedAt > nothingSaidTimeout { stop() }
    }

    // MARK: Menu actions

    func toggleFromMenu() {
        if isActive { stop() } else { start() }
        gesture.reset()
    }

    // MARK: Hotkey gesture → actions

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func apply(_ action: HotkeyGesture.Action?) {
        switch action {
        case .start?:
            if state == .listening, trigger == .voice {
                // A tap during voice dictation ends it.
                gesture.reset()
                stop()
            } else {
                start()
            }
        case .stop?: stop()
        case .cancel?: cancel()
        default: break
        }
    }

    // MARK: Dictation lifecycle

    func start() {
        if state == .armed {
            // Hotkey pressed while listening for "Hey Jarvis": restart as a normal
            // hotkey session. The armed session is cancelled first to free the mic.
            // .starting (not .idle) so the re-arm timer can't grab the mic in between;
            // cancelRequested drops wake-session results still in flight.
            state = .starting
            cancelRequested = true
            stopRequested = false
            Task {
                await armTask?.value
                await engine.cancel()
                let releasedAlready = stopRequested // quick push-to-talk during the switch
                state = .idle
                start()
                if releasedAlready { stopRequested = true }
            }
            return
        }
        guard state == .idle else { return }
        guard Permissions.allGranted else {
            gesture.reset()
            Task { await Permissions.requestAll() }
            status = "Grant Microphone, Speech Recognition and Accessibility, then try again."
            NotificationCenter.default.post(name: .jarvisNeedsPermissions, object: nil)
            return
        }
        state = .starting
        trigger = .hotkey
        stopRequested = false
        stopPhraseOutput = nil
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
            rearmIfNeeded()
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
            rearmIfNeeded()
        }
    }

    // MARK: Results

    private func handle(text: String, isFinal: Bool, words: [TimedWord]) {
        guard !cancelRequested else { return }
        switch state {
        case .armed:
            handleArmed(text: text, isFinal: isFinal, words: words)
        case .starting, .listening, .finishing:
            let before = output()
            transcript.apply(text, isFinal: isFinal)
            if output() != before { lastSpeechAt = Self.now }
            // "Stop Jarvis" / "Thanks Jarvis": freeze the text before it and stop now.
            if stopPhraseOutput == nil, let kept = StopPhrase.textBeforeStop(in: rawOutput()) {
                stopPhraseOutput = kept
                typeCurrent()
                stop()
                return
            }
            typeCurrent()
        case .idle:
            break
        }
    }

    /// The text that should end up in the target app.
    private func output() -> String {
        stopPhraseOutput ?? rawOutput()
    }

    private func rawOutput() -> String {
        switch trigger {
        case .hotkey: return transcript.text
        case .voice: return WakePhrase.textAfterWake(in: transcript.text) ?? ""
        }
    }

    private func typeCurrent() {
        if settings.insertMode == .live { injector.update(to: output()) }
    }

    private func commit() {
        let text = output()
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
