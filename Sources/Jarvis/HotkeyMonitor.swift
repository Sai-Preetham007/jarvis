import AppKit
import CoreGraphics

/// Which key triggers dictation. Modifier-only keys work well: you can hold them
/// without typing anything, like Claude Code's hold-to-talk.
enum HotkeyChoice: String, CaseIterable, Identifiable {
    case rightOption, rightCommand, rightControl, fn

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rightOption: return "Right ⌥ Option"
        case .rightCommand: return "Right ⌘ Command"
        case .rightControl: return "Right ⌃ Control"
        case .fn: return "fn / 🌐 Globe"
        }
    }

    var keyCode: UInt16 {
        switch self {
        case .rightOption: return 61
        case .rightCommand: return 54
        case .rightControl: return 62
        case .fn: return 63
        }
    }

    /// Device-specific flag bits, so the left and right keys are told apart.
    var flagMask: UInt {
        switch self {
        case .rightOption: return 0x40      // NX_DEVICERALTKEYMASK
        case .rightCommand: return 0x10     // NX_DEVICERCMDKEYMASK
        case .rightControl: return 0x2000   // NX_DEVICERCTLKEYMASK
        case .fn: return NSEvent.ModifierFlags.function.rawValue
        }
    }
}

/// Watches the keyboard system-wide for the hotkey going down and up.
/// Global monitoring needs the Accessibility permission.
final class HotkeyMonitor {
    var choice: HotkeyChoice = .rightOption { didSet { isDown = false } }
    var onDown: (() -> Void)?
    var onUp: (() -> Void)?
    var onOtherKey: (() -> Void)?

    private var monitors: [Any] = []
    private var isDown = false

    func start() {
        stop()
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] e in self?.handle(e) }) {
            monitors.append(g)
        }
        if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in self?.handle(e); return e }) {
            monitors.append(l)
        }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
    }

    private func handle(_ e: NSEvent) {
        switch e.type {
        case .keyDown:
            if e.cgEvent?.getIntegerValueField(.eventSourceUserData) == TextInjector.eventMarker { return }
            if isDown { onOtherKey?() }
        case .flagsChanged:
            guard e.keyCode == choice.keyCode else {
                // Another modifier pressed alongside ours (e.g. ⌥⇧) → it's a shortcut.
                if isDown { onOtherKey?() }
                return
            }
            let pressed = (e.modifierFlags.rawValue & choice.flagMask) != 0
            guard pressed != isDown else { return }
            isDown = pressed
            pressed ? onDown?() : onUp?()
        default:
            break
        }
    }
}
