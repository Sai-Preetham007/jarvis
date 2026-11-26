// Plain-Swift checks for JarvisCore. Runs with only the Command Line Tools
// installed (no Xcode, no test-framework macros):  make test
import Foundation
import JarvisCore

nonisolated(unsafe) var failures = 0
nonisolated(unsafe) var passes = 0

func expect(_ ok: @autoclosure () -> Bool, _ line: UInt = #line) {
    if ok() { passes += 1 } else { failures += 1; print("✘ check failed at JarvisCoreChecks/main.swift:\(line)") }
}


enum TextDiffTests {
    static func correctsTailOnly() {
        expect(TextDiff.edit(from: "hello word", to: "hello world") == TextEdit(backspaces: 1, insert: "ld"))
        expect(TextDiff.edit(from: "hello world", to: "hello word") == TextEdit(backspaces: 2, insert: "d"))
        expect(TextDiff.edit(from: "I scream", to: "ice cream") == TextEdit(backspaces: 8, insert: "ice cream"))
    }

    static func appendAndClear() {
        expect(TextDiff.edit(from: "", to: "hi") == TextEdit(backspaces: 0, insert: "hi"))
        expect(TextDiff.edit(from: "hi", to: "") == TextEdit(backspaces: 2, insert: ""))
        expect(TextDiff.edit(from: "same", to: "same").isEmpty)
    }

    static func countsGraphemesNotBytes() {
        expect(TextDiff.edit(from: "café 👍🏽", to: "café") == TextEdit(backspaces: 2, insert: ""))
    }

    static func replayReproducesTarget() {
        // Simulate typing a stream of partials and check the screen ends up correct.
        let partials = ["the", "the quick", "the quack", "the quick brown", "The quick brown fox."]
        var screen = ""
        for p in partials {
            let e = TextDiff.edit(from: screen, to: p)
            screen.removeLast(e.backspaces)
            screen += e.insert
            expect(screen == p)
        }
    }
}

enum TranscriptTests {
    static func volatileReplacesFinalAppends() {
        var t = Transcript()
        t.apply("hello", isFinal: false)
        expect(t.text == "hello")
        t.apply("hello there", isFinal: false)
        expect(t.text == "hello there")
        t.apply("Hello there.", isFinal: true)
        expect(t.text == "Hello there.")
        t.apply("how are", isFinal: false)
        expect(t.text == "Hello there. how are")
        t.apply(" How are you?", isFinal: true)
        expect(t.text == "Hello there. How are you?")
    }

    static func noSpaceBeforePunctuation() {
        var t = Transcript()
        t.apply("Yes", isFinal: true)
        t.apply(", indeed", isFinal: true)
        expect(t.text == "Yes, indeed")
    }

    static func trimsLeadingSpace() {
        var t = Transcript()
        t.apply("  Hi", isFinal: false)
        expect(t.text == "Hi")
    }
}

enum HotkeyGestureTests {
    static func holdIsPushToTalk() {
        var g = HotkeyGesture()
        expect(g.keyDown(at: 0) == .start)
        expect(g.isRecording)
        expect(g.keyUp(at: 2.0) == .stop)
        expect(!g.isRecording)
    }

    static func tapTogglesOnThenOff() {
        var g = HotkeyGesture()
        expect(g.keyDown(at: 0) == .start)
        expect(g.keyUp(at: 0.1) == .none)
        expect(g.isRecording)
        expect(g.keyDown(at: 5) == .stop)
        expect(g.keyUp(at: 5.1) == .none)
        expect(!g.isRecording)
        expect(g.keyDown(at: 6) == .start) // ready again
    }

    static func modifierUseCancels() {
        var g = HotkeyGesture()
        _ = g.keyDown(at: 0)
        expect(g.otherKeyPressed() == .cancel)
        expect(g.keyUp(at: 0.5) == .none)
        expect(!g.isRecording)
    }

    static func typingWhileLatchedDoesNotCancel() {
        var g = HotkeyGesture()
        _ = g.keyDown(at: 0)
        _ = g.keyUp(at: 0.1)
        expect(g.otherKeyPressed() == .none)
        expect(g.isRecording)
    }

    static func resetWhileHeldWaitsForRelease() {
        var g = HotkeyGesture()
        _ = g.keyDown(at: 0)
        g.reset()
        expect(g.keyDown(at: 0.5) == .none) // repeat while still held
        expect(g.keyUp(at: 1) == .none)
        expect(g.keyDown(at: 2) == .start)
    }
}

let suites: [(String, [() -> Void])] = [
    ("TextDiff", [TextDiffTests.correctsTailOnly, TextDiffTests.appendAndClear, TextDiffTests.countsGraphemesNotBytes, TextDiffTests.replayReproducesTarget]),
    ("Transcript", [TranscriptTests.volatileReplacesFinalAppends, TranscriptTests.noSpaceBeforePunctuation, TranscriptTests.trimsLeadingSpace]),
    ("HotkeyGesture", [HotkeyGestureTests.holdIsPushToTalk, HotkeyGestureTests.tapTogglesOnThenOff, HotkeyGestureTests.modifierUseCancels, HotkeyGestureTests.typingWhileLatchedDoesNotCancel, HotkeyGestureTests.resetWhileHeldWaitsForRelease]),
]
for (name, tests) in suites {
    tests.forEach { $0() }
    print("• \(name): \(tests.count) tests run")
}
if failures > 0 {
    print("✘ \(failures) failed, \(passes) passed")
    exit(1)
}
print("✔ all \(passes) checks passed")
