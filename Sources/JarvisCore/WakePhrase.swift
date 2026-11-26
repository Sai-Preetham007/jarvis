import Foundation

/// Finds the "Hey Jarvis" wake phrase in a running transcript and returns what was
/// said after it. That remainder is the dictation.
public enum WakePhrase {
    /// "hey jarvis", "Hi, Jarvis!", "okay jarvis" … plus a few common mis-hearings of
    /// the name. Case- and punctuation-insensitive.
    static let pattern = try! NSRegularExpression(
        pattern: #"\b(?:hey|hi|hay|ok|okay)[\s,.!?]+(?:jarvis|jarvas|jervis|jarvi)\b[\s,.!?:;-]*"#,
        options: [.caseInsensitive]
    )

    public static func contains(_ text: String) -> Bool {
        pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    /// How many times the wake phrase appears ("hey Jarvis … hey Jarvis" → 2).
    public static func count(in text: String) -> Int {
        pattern.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    /// Text spoken after a wake phrase, tidied up to start a sentence. `occurrence`
    /// picks which one (0 = the first); if the text now has fewer, the last is used.
    /// Returns nil if there is no wake phrase. Returns "" if nothing has been said
    /// after it yet.
    public static func textAfterWake(in text: String, occurrence: Int = 0) -> String? {
        let matches = pattern.matches(in: text, range: NSRange(text.startIndex..., in: text))
        guard let m = matches.indices.contains(occurrence) ? matches[occurrence] : matches.last,
              let r = Range(m.range, in: text) else { return nil }
        var rest = String(text[r.upperBound...])
        rest = String(rest.drop(while: { $0.isWhitespace || ",.!?:;-".contains($0) }))
        guard let first = rest.first else { return "" }
        return first.uppercased() + rest.dropFirst()
    }

    /// The last `count` words of `text`. Kept between wake-listening segments so a
    /// phrase split across two segments ("hey" | "Jarvis") is still caught.
    public static func tail(_ text: String, words count: Int = 2) -> String {
        text.split(whereSeparator: \.isWhitespace).suffix(count).joined(separator: " ")
    }
}
