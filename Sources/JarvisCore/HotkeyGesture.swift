import Foundation

/// One hotkey, two ways to use it (same as Claude Code voice dictation):
///
/// - **Push-to-talk:** hold the key, speak, release, and recording stops.
/// - **Tap to toggle:** a quick tap (shorter than `holdThreshold`) leaves recording on.
///   Tap again to stop.
///
/// Recording starts on key-down in both cases, so no speech is lost while we wait to
/// find out which gesture it is.
public struct HotkeyGesture: Sendable {
    public enum Action: Equatable, Sendable {
        case none
        case start
        case stop
        /// The key was used as a normal modifier (e.g. ⌥+arrow), not for dictation.
        case cancel
    }

    enum Phase: Equatable, Sendable {
        case idle
        case pressed(at: TimeInterval) // recording, gesture not decided yet
        case latched                   // tap-to-toggle: recording, key released
        case stopping                  // stop sent on key-down, waiting for key-up
    }

    public var holdThreshold: TimeInterval
    private(set) var phase: Phase = .idle

    public init(holdThreshold: TimeInterval = 0.3) {
        self.holdThreshold = holdThreshold
    }

    public var isRecording: Bool {
        switch phase {
        case .pressed, .latched: return true
        case .idle, .stopping: return false
        }
    }

    public mutating func keyDown(at t: TimeInterval) -> Action {
        switch phase {
        case .idle:
            phase = .pressed(at: t)
            return .start
        case .latched:
            phase = .stopping
            return .stop
        case .pressed, .stopping:
            return .none // key repeat / duplicate event
        }
    }

    public mutating func keyUp(at t: TimeInterval) -> Action {
        switch phase {
        case .pressed(let t0):
            if t - t0 < holdThreshold {
                phase = .latched
                return .none
            }
            phase = .idle
            return .stop
        case .stopping:
            phase = .idle
            return .none
        case .idle, .latched:
            return .none
        }
    }

    /// Another key was pressed while the hotkey was held down, so it's being used as
    /// a modifier, not for dictation.
    public mutating func otherKeyPressed() -> Action {
        if case .pressed = phase {
            phase = .idle
            return .cancel
        }
        return .none
    }

    /// Recording was stopped some other way (menu, error). Forget the gesture.
    public mutating func reset() {
        // If the key is still physically down, wait for its key-up before accepting
        // a new press.
        if case .pressed = phase { phase = .stopping } else { phase = .idle }
    }
}
