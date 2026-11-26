import Combine
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var controller: DictationController
    @StateObject private var perms = PermissionStatus()
    @StateObject private var enrollment: VoiceEnrollment

    init(settings: AppSettings, controller: DictationController) {
        self.settings = settings
        self.controller = controller
        _enrollment = StateObject(wrappedValue: VoiceEnrollment(controller: controller))
    }
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section("Dictation") {
                Picker("Hotkey", selection: $settings.hotkey) {
                    ForEach(HotkeyChoice.allCases) { Text($0.title).tag($0) }
                }
                Text("Hold to talk, release to stop. Or tap once to start and tap again to stop.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Say “Hey Jarvis” to start", isOn: $settings.wakeWord)
                Picker("Stop after silence", selection: $settings.silenceSeconds) {
                    ForEach([2.0, 3.0, 5.0, 8.0, 12.0], id: \.self) { Text("\(Int($0)) seconds").tag($0) }
                }
                .disabled(!settings.wakeWord)
                Text("Say “Hey Jarvis”, then speak. Say “Stop Jarvis” or “Thanks Jarvis” to finish (not typed), stay quiet for the time above, or tap the hotkey. Keeps the mic on (on-device only).")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Insert text", selection: $settings.insertMode) {
                    ForEach(InsertMode.allCases) { Text($0.title).tag($0) }
                }
                TextField("Language (e.g. en_US, en_IN)", text: $settings.localeID)
            }
            Section("Only my voice") {
                Toggle("Respond only to my voice", isOn: $settings.voiceLock)
                    .disabled(controller.voiceProfile == nil || !settings.wakeWord)
                Picker("Strictness", selection: $settings.voiceStrictness) {
                    ForEach(VoiceStrictness.allCases) { Text($0.title).tag($0) }
                }
                .disabled(controller.voiceProfile == nil || !settings.voiceLock || !settings.wakeWord)
                Text(voiceSummary).font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button(controller.voiceProfile == nil ? "Set up my voice…" : "Record again…") { enrollment.enroll() }
                    Button("Test") { enrollment.test() }
                        .disabled(controller.voiceProfile == nil)
                    Spacer()
                    if controller.voiceProfile != nil {
                        Button("Remove", role: .destructive) { enrollment.remove() }
                    }
                }
                .disabled(enrollment.isBusy || controller.isActive)
                if enrollment.isBusy {
                    HStack(spacing: 8) {
                        Image(systemName: "mic.fill").foregroundStyle(.red)
                        Text(enrollment.message).bold()
                    }
                } else if !enrollment.message.isEmpty {
                    Text(enrollment.message).font(.caption)
                }
                if !controller.lastVoiceCheck.isEmpty {
                    Text(controller.lastVoiceCheck).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("General") {
                Toggle("Play start/stop sounds", isOn: $settings.playSounds)
                Toggle("Show listening overlay", isOn: $settings.showOverlay)
                Toggle("Launch at login", isOn: $settings.launchAtLogin)
            }
            Section("Permissions") {
                PermissionRow(name: "Microphone", granted: perms.mic) {
                    Task { _ = await Permissions.requestMicrophone(); Permissions.openSettings("Privacy_Microphone") }
                }
                PermissionRow(name: "Speech Recognition", granted: perms.speech) {
                    Task { _ = await Permissions.requestSpeech(); Permissions.openSettings("Privacy_SpeechRecognition") }
                }
                PermissionRow(name: "Accessibility (hotkey + typing)", granted: perms.ax) {
                    Permissions.requestAccessibility()
                    Permissions.openSettings("Privacy_Accessibility")
                }
            }
            if !controller.status.isEmpty {
                Text(controller.status).font(.caption).foregroundStyle(.orange)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .onReceive(timer) { _ in
            if perms.refresh() { controller.restartHotkeyMonitor() }
        }
        .onChange(of: settings.hotkey) { _, new in controller.setHotkey(new) }
        .onChange(of: settings.wakeWord) { _, _ in controller.wakeWordSettingChanged() }
        .onChange(of: settings.localeID) { _, _ in controller.warmUp() }
    }
}

extension SettingsView {
    private var voiceSummary: String {
        guard controller.voiceProfile != nil else {
            return "Not set up: anyone who says “Hey Jarvis” near your Mac can start dictation. Set up your voice (5 short recordings) so only you can. The hotkey always works."
        }
        guard settings.voiceLock else { return "Your voice is saved, but anyone can use “Hey Jarvis” while this is off." }
        return "Only your voice can start dictation with “Hey Jarvis”. Checked on your Mac; nothing is uploaded. The hotkey always works."
    }
}

private struct PermissionRow: View {
    let name: String
    let granted: Bool
    let action: () -> Void

    var body: some View {
        HStack {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(granted ? .green : .orange)
            Text(name)
            Spacer()
            if !granted { Button("Grant…", action: action) }
        }
    }
}

/// Live permission state for the settings window (polled once a second).
final class PermissionStatus: ObservableObject {
    @Published var mic = Permissions.microphone
    @Published var speech = Permissions.speech
    @Published var ax = Permissions.accessibility

    /// Returns true when Accessibility was just granted.
    func refresh() -> Bool {
        let wasAX = ax
        mic = Permissions.microphone
        speech = Permissions.speech
        ax = Permissions.accessibility
        return ax && !wasAX
    }
}
