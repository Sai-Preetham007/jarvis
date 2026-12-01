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

    var keyCode: Int64 {
        switch self {
        case .rightOption: return 61
        case .rightCommand: return 54
        case .rightControl: return 62
        case .fn: return 63
        }
    }

    /// Device-specific flag bits, so the left and right keys are told apart.
    var flagMask: UInt64 {
        switch self {
        case .rightOption: return 0x40      // NX_DEVICERALTKEYMASK
        case .rightCommand: return 0x10     // NX_DEVICERCMDKEYMASK
        case .rightControl: return 0x2000   // NX_DEVICERCTLKEYMASK
        case .fn: return CGEventFlags.maskSecondaryFn.rawValue
        }
    }
}

/// Watches the keyboard system-wide for the hotkey going down and up, using a
/// listen-only CGEvent tap (it observes and never blocks or changes your typing).
///
/// The tap can only be created once Accessibility is granted. `ensureRunning()` is
/// called periodically, so the hotkey starts working as soon as permission appears,
/// with no relaunch needed.
final class HotkeyMonitor {
    var choice: HotkeyChoice = .rightOption { didSet { isDown = false } }
    /// Key went down; `true` if Shift was already held (Shift + key = voice command).
    var onDown: ((Bool) -> Void)?
    var onUp: (() -> Void)?
    var onOtherKey: (() -> Void)?
    /// ⌃⌥P pressed: pause / resume Jarvis's listening.
    var onPauseKey: (() -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var isDown = false
    /// The current press started with Shift held: letting go of Shift is not a shortcut.
    private var shiftAtDown = false
    // Double-tap Right ⌥ = pause / resume. A tap counts only if it was quick and nothing else
    // (a key, a click, another modifier) happened while Right ⌥ was held, so ⌥-shortcuts never count.
    private var cmdDownAt: TimeInterval?
    private var cmdClean = false
    private var lastCmdTap: TimeInterval = 0
    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    var isActive: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    /// Creates the tap if it isn't running yet. Returns whether the hotkey is live.
    @discardableResult
    func ensureRunning() -> Bool {
        if let tap {
            if !CGEvent.tapIsEnabled(tap: tap) { CGEvent.tapEnable(tap: tap, enable: true) }
            return CGEvent.tapIsEnabled(tap: tap)
        }
        let mask = (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.rightMouseDown.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            if let refcon {
                Unmanaged<HotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue().handle(type, event)
            }
            return Unmanaged.passUnretained(event)
        }
        guard let newTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: CGEventMask(mask),
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            return false // not permitted yet (Accessibility / Input Monitoring)
        }
        tap = newTap
        source = CFMachPortCreateRunLoopSource(nil, newTap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: newTap, enable: true)
        NSLog("Jarvis: hotkey tap active (\(choice.title))")
        return true
    }

    private func trackRightOption(pressed: Bool, at now: TimeInterval) {
        if pressed {
            cmdDownAt = now
            cmdClean = true
            return
        }
        defer { cmdDownAt = nil }
        guard cmdClean, let down = cmdDownAt, now - down < 0.3 else {
            NSLog("Jarvis pause: tap rejected (clean=\(cmdClean), held=\(cmdDownAt.map { now - $0 } ?? -1))")
            lastCmdTap = 0; return
        }
        NSLog("Jarvis pause: tap ok, gap since last tap \(now - lastCmdTap)")
        if now - lastCmdTap < 0.45 {
            lastCmdTap = 0
            onPauseKey?()
        } else {
            lastCmdTap = now
        }
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        isDown = false
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        case .leftMouseDown, .rightMouseDown:
            cmdClean = false // ⌥-click is not a tap
        case .keyDown:
            if event.getIntegerValueField(.eventSourceUserData) == TextInjector.eventMarker { return }
            cmdClean = false
            // ⌃⌥P (exactly Control + Option, nothing else held), ignoring key repeat.
            let f = event.flags
            if event.getIntegerValueField(.keyboardEventKeycode) == 35, f.contains(.maskControl), f.contains(.maskAlternate),
               !f.contains(.maskCommand), !f.contains(.maskShift),
               event.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
                onPauseKey?()
                return
            }
            if isDown { onOtherKey?() }
        case .flagsChanged:
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            if code != 61 { cmdClean = false }
            if code == 61 {
                // Pause gesture works whichever key is the dictation hotkey.
                // Use when the key was physically pressed, not when this (possibly busy) thread
                // got the event, so a slow main thread can't turn a quick tap into a slow one.
                trackRightOption(pressed: (event.flags.rawValue & 0x40) != 0,
                                 at: TimeInterval(event.timestamp) / 1_000_000_000)
                if choice != .rightOption, !isDown { return }
            }
            guard code == choice.keyCode else {
                // Shift held from the start of a command press: changing it is fine.
                if shiftAtDown, code == 56 || code == 60 { return }
                // Another modifier pressed alongside ours (e.g. ⌥⇧) → it's a shortcut.
                if isDown { onOtherKey?() }
                return
            }
            let pressed = (event.flags.rawValue & choice.flagMask) != 0
            guard pressed != isDown else { return }
            isDown = pressed
            if pressed {
                shiftAtDown = event.flags.contains(.maskShift)
                onDown?(shiftAtDown)
            } else {
                onUp?()
            }
        default:
            break
        }
    }
}
