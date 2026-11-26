import Foundation

/// Spoken commands that end dictation: "Stop Jarvis", "Thanks Jarvis" ("Thank you
/// Jarvis", "OK stop Jarvis" …). The phrase itself is never typed.
public enum StopPhrase {
    static let pattern = try! NSRegularExpression(
        pattern: #"[\s,]*\b(?:(?:ok(?:ay)?[\s,]+)?stop|thanks|thank\s+you)[\s,.!?]+(?:jarvis|jarvas|jervis|jarvi)\b[\s,.!?]*$"#,
        options: [.caseInsensitive]
    )

    /// If `text` ends with a stop phrase, returns the text before it (the dictation
    /// to keep). Otherwise returns nil.
    public static func textBeforeStop(in text: String) -> String? {
        guard let m = pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(m.range, in: text) else { return nil }
        return String(text[..<r.lowerBound])
    }
}
