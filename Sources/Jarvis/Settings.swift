import Foundation
import ServiceManagement

enum InsertMode: String, CaseIterable, Identifiable {
    /// Text appears as you speak and corrects itself in place (like Claude Code).
    case live
    /// Text is pasted in one go when you stop. For apps that dislike synthetic typing.
    case pasteWhenDone

    var id: String { rawValue }
    var title: String {
        switch self {
        case .live: return "Live typing (streams as you speak)"
        case .pasteWhenDone: return "Paste when done"
        }
    }
}

final class AppSettings: ObservableObject {
    private let d = UserDefaults.standard

    @Published var hotkey: HotkeyChoice { didSet { d.set(hotkey.rawValue, forKey: "hotkey") } }
    @Published var insertMode: InsertMode { didSet { d.set(insertMode.rawValue, forKey: "insertMode") } }
    @Published var localeID: String { didSet { d.set(localeID, forKey: "localeID") } }
    @Published var playSounds: Bool { didSet { d.set(playSounds, forKey: "playSounds") } }
    @Published var showOverlay: Bool { didSet { d.set(showOverlay, forKey: "showOverlay") } }
    /// Listen for "Hey Jarvis" to start dictation hands-free (keeps the mic on).
    /// Off by default: the mic stays closed until you press the hotkey.
    @Published var wakeWord: Bool { didSet { d.set(wakeWord, forKey: "wakeWord") } }
    /// "Hey Jarvis, open Spotify": what follows the wake word is run as a command
    /// instead of being typed. (Shift + hotkey is always a command.)
    @Published var wakeRunsCommands: Bool { didSet { d.set(wakeRunsCommands, forKey: "wakeRunsCommands") } }
    /// Subtract the Mac's own speaker sound from the microphone (Apple voice processing), so music
    /// and videos don't drown out your voice. Read by AudioCapture at the start of each listening session.
    @Published var echoCancellation: Bool { didSet { d.set(echoCancellation, forKey: "echoCancellation") } }
    /// Turn the Mac's sound down while a "Hey Jarvis" command is being spoken, then put it back.
    @Published var duckWhileListening: Bool { didSet { d.set(duckWhileListening, forKey: "duckWhileListening") } }
    /// After a voice command, keep listening this long for the next one without
    /// needing "Hey Jarvis" again. Each command restarts the countdown. 0 = off.
    @Published var followUpSeconds: Double { didSet { d.set(followUpSeconds, forKey: "followUpSeconds") } }
    /// After "Hey Jarvis", stop once you've been quiet this long.
    @Published var silenceSeconds: Double { didSet { d.set(silenceSeconds, forKey: "silenceSeconds") } }
    /// Only the enrolled owner's voice can start dictation with "Hey Jarvis".
    @Published var voiceLock: Bool { didSet { d.set(voiceLock, forKey: "voiceLock") } }
    @Published var voiceStrictness: VoiceStrictness { didSet { d.set(voiceStrictness.rawValue, forKey: "voiceStrictness") } }
    /// The first-launch welcome guide has been completed (or closed).
    @Published var onboardingDone: Bool { didSet { d.set(onboardingDone, forKey: "onboardingDone") } }
    @Published var launchAtLogin: Bool {
        didSet {
            do {
                if launchAtLogin { try SMAppService.mainApp.register() }
                else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Jarvis: launch-at-login change failed: \(error)")
            }
        }
    }

    init() {
        hotkey = HotkeyChoice(rawValue: d.string(forKey: "hotkey") ?? "") ?? .rightOption
        insertMode = InsertMode(rawValue: d.string(forKey: "insertMode") ?? "") ?? .live
        // "en_US@rg=inzzzz" → "en_US": the region override isn't a language.
        localeID = String((d.string(forKey: "localeID") ?? Locale.current.identifier).split(separator: "@").first ?? "en_US")
        playSounds = d.object(forKey: "playSounds") as? Bool ?? true
        showOverlay = d.object(forKey: "showOverlay") as? Bool ?? true
        wakeWord = d.object(forKey: "wakeWord") as? Bool ?? false
        wakeRunsCommands = d.object(forKey: "wakeRunsCommands") as? Bool ?? true
        echoCancellation = d.object(forKey: "echoCancellation") as? Bool ?? false
        duckWhileListening = d.object(forKey: "duckWhileListening") as? Bool ?? true
        followUpSeconds = d.object(forKey: "followUpSeconds") as? Double ?? 120
        silenceSeconds = d.object(forKey: "silenceSeconds") as? Double ?? 3
        voiceLock = d.object(forKey: "voiceLock") as? Bool ?? true
        voiceStrictness = VoiceStrictness(rawValue: d.string(forKey: "voiceStrictness") ?? "") ?? .balanced
        onboardingDone = d.bool(forKey: "onboardingDone")
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    var locale: Locale { Locale(identifier: localeID) }
}
