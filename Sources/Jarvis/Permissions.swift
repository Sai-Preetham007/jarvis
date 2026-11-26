import AppKit
import AVFoundation
import ApplicationServices
import Speech

/// The three macOS permissions Jarvis needs.
enum Permissions {
    static var microphone: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    static var speech: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized
    }

    /// Needed to watch the hotkey system-wide and to type into other apps.
    static var accessibility: Bool { AXIsProcessTrusted() }

    static var allGranted: Bool { microphone && speech && accessibility }

    static func requestMicrophone() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    static func requestSpeech() async -> Bool {
        await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
    }

    /// Shows the system prompt that sends the user to System Settings → Accessibility.
    static func requestAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func requestAll() async {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined { _ = await requestMicrophone() }
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined { _ = await requestSpeech() }
        if !accessibility { requestAccessibility() }
    }

    static func openSettings(_ pane: String) {
        // pane: "Privacy_Microphone", "Privacy_SpeechRecognition", "Privacy_Accessibility"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
