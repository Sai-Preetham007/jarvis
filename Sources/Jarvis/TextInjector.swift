import AppKit
import CoreGraphics
import JarvisCore

/// Types text into whichever app has keyboard focus by posting synthetic key events.
/// Needs the Accessibility permission.
final class TextInjector {
    /// Marks our own events so the hotkey monitor can ignore them.
    static let eventMarker: Int64 = 0x4A41_5256 // "JARV"

    private let source = CGEventSource(stateID: .privateState)
    /// What we believe we've typed so far in this dictation session.
    private(set) var typed = ""

    func reset() { typed = "" }

    /// Live mode: bring the on-screen text in line with `target` using the fewest
    /// backspaces and keystrokes. This is the in-place self-correction.
    func update(to target: String) {
        let edit = TextDiff.edit(from: typed, to: target)
        guard !edit.isEmpty else { return }
        for _ in 0..<edit.backspaces { tapKey(51) } // kVK_Delete
        type(edit.insert)
        typed = target
    }

    /// Paste mode: put the whole text in at once through the clipboard, then restore
    /// the clipboard. More reliable in apps that handle synthetic typing badly.
    func paste(_ text: String) {
        guard !text.isEmpty else { return }
        let pb = NSPasteboard.general
        let saved = pb.pasteboardItems?.compactMap { item -> NSPasteboardItem? in
            let copy = NSPasteboardItem()
            for t in item.types { if let d = item.data(forType: t) { copy.setData(d, forType: t) } }
            return copy
        } ?? []
        pb.clearContents()
        pb.setString(text, forType: .string)
        tapKey(9, flags: .maskCommand) // ⌘V
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            pb.clearContents()
            if !saved.isEmpty { pb.writeObjects(saved) }
        }
        typed = text
    }

    // MARK: - Low level

    private func type(_ text: String) {
        // CGEvent carries at most ~20 UTF-16 units per event. Chunk on character
        // boundaries so emoji/surrogate pairs are never split.
        var chunk: [UniChar] = []
        func flush() {
            guard !chunk.isEmpty else { return }
            post(keyCode: 0, down: true, unicode: chunk)
            post(keyCode: 0, down: false, unicode: chunk)
            chunk.removeAll()
        }
        for ch in text {
            let units = Array(String(ch).utf16)
            if chunk.count + units.count > 16 { flush() }
            chunk += units
        }
        flush()
    }

    private func tapKey(_ code: CGKeyCode, flags: CGEventFlags = []) {
        post(keyCode: code, down: true, flags: flags)
        post(keyCode: code, down: false, flags: flags)
    }

    private func post(keyCode: CGKeyCode, down: Bool, flags: CGEventFlags = [], unicode: [UniChar]? = nil) {
        guard let e = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: down) else { return }
        // Explicit flags: the user may be physically holding the hotkey modifier (⌥),
        // which must not turn our letters into ⌥-characters.
        e.flags = flags
        if let unicode { e.keyboardSetUnicodeString(stringLength: unicode.count, unicodeString: unicode) }
        e.setIntegerValueField(.eventSourceUserData, value: Self.eventMarker)
        e.post(tap: .cghidEventTap)
    }
}
