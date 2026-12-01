import AppKit
import SwiftUI

/// Product name, copy and visual style shared by the welcome guide, Settings and overlay.
enum Brand {
    /// "Jarvis" for the voice-typing app, "Jarvis Control" for the system-control app (from Info.plist).
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Jarvis"
    /// Each app keeps its own files (voiceprint, command log) so the two never touch each other's data.
    static var supportFolderName: String { name }
    static let tagline = "Talk. It types."
    static let pitch = "Real-time voice dictation for every app on your Mac. Private, offline, and tuned to your voice."

    // Colors from the app icon: lavender glow and blue-violet on a deep blue-violet night.
    static let lavender = Color(red: 0xB6 / 255, green: 0x8F / 255, blue: 0xF6 / 255)
    static let iris = Color(red: 0x8C / 255, green: 0x86 / 255, blue: 1)
    static let night = Color(red: 0x0E / 255, green: 0x0D / 255, blue: 0x24 / 255)
    static let indigo = Color(red: 0x1C / 255, green: 0x18 / 255, blue: 0x46 / 255)
    static let purple = Color(red: 0x3E / 255, green: 0x2A / 255, blue: 0x78 / 255)
    static let success = Color(red: 0x3D / 255, green: 0xDC / 255, blue: 0x97 / 255)

    static var accent: LinearGradient {
        LinearGradient(colors: [lavender, iris], startPoint: .leading, endPoint: .trailing)
    }
    static var background: LinearGradient {
        LinearGradient(colors: [night, indigo, purple], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    /// The three promises, used on the welcome screen and in About.
    static let features: [(icon: String, title: String, detail: String)] = [
        ("waveform", "Words appear as you speak",
         "Streaming dictation into any app: email, Slack, docs, notes, code and the terminal."),
        ("person.wave.2.fill", "Hands-free with “Hey Jarvis”",
         "Start by voice and finish with “Thanks Jarvis”. Or just hold a key."),
        ("lock.shield.fill", "Private by design",
         "Runs entirely on your Mac. No account, no cloud. Your voice never leaves this Mac."),
    ]
}

/// The app icon at any size.
struct AppIconView: View {
    var size: CGFloat
    var body: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

/// Text filled with the lavender → blue-violet accent.
struct GradientText: View {
    let text: String
    let font: Font
    init(_ text: String, font: Font) { self.text = text; self.font = font }
    var body: some View {
        Text(text).font(font).foregroundStyle(Brand.accent)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Brand.night)
            .padding(.horizontal, 22)
            .padding(.vertical, 10)
            .background(Capsule().fill(Brand.accent))
            .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .contentShape(Capsule())
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Capsule().fill(.white.opacity(configuration.isPressed ? 0.16 : 0.08)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
            .opacity(enabled ? 1 : 0.4)
            .contentShape(Capsule())
    }
}

/// Rounded tile with a gradient SF Symbol, used for feature and permission rows.
struct IconTile: View {
    let symbol: String
    var size: CGFloat = 40
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(LinearGradient(colors: [Brand.lavender.opacity(0.22), Brand.iris.opacity(0.22)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).strokeBorder(.white.opacity(0.12)))
            .overlay(Image(systemName: symbol)
                .font(.system(size: size * 0.45, weight: .semibold))
                .foregroundStyle(Brand.accent))
            .frame(width: size, height: size)
    }
}

/// A keyboard key drawn as a keycap ("Right ⌥").
struct Keycap: View {
    let label: String
    var body: some View {
        Text(label)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.white.opacity(0.12)))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white.opacity(0.22)))
    }
}

/// A dark card on the brand background.
struct Card<Content: View>: View {
    /// Stretch to the full height offered (for equal-height cards in a row).
    var fill = false
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: fill ? .infinity : nil, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.10)))
    }
}

extension HotkeyChoice {
    /// Short keycap label: "Right ⌥", "fn".
    var keycap: String {
        switch self {
        case .rightOption: return "Right ⌥"
        case .rightCommand: return "Right ⌘"
        case .rightControl: return "Right ⌃"
        case .fn: return "fn"
        }
    }
}

/// A mutable value owned by a view. Used instead of `@State`, whose macro plugin
/// isn't available when building with only the Command Line Tools.
final class ViewState<Value>: ObservableObject {
    @Published var value: Value
    init(_ value: Value) { self.value = value }
}
