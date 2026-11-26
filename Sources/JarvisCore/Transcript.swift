/// Builds the running transcript from streaming recognizer results.
///
/// The recognizer emits two kinds of result:
/// - **volatile** (interim): its best guess for the audio not yet locked in. Each new
///   volatile result *replaces* the previous one.
/// - **final**: text that will no longer change. It is appended for good, and the
///   volatile part is cleared.
public struct Transcript: Equatable, Sendable {
    public private(set) var finalized: String = ""
    public private(set) var volatile: String = ""

    public init() {}

    /// Everything to show right now: locked text followed by the current guess.
    public var text: String { Transcript.join(finalized, volatile) }

    public mutating func apply(_ segment: String, isFinal: Bool) {
        if isFinal {
            finalized = Transcript.join(finalized, segment)
            volatile = ""
        } else {
            volatile = segment
        }
    }

    /// Joins two segments with exactly one space between words, and no space
    /// before punctuation.
    static func join(_ a: String, _ b: String) -> String {
        let a = a.trimmingLeadingWhitespace()
        if a.isEmpty { return b.trimmingLeadingWhitespace() }
        if b.isEmpty { return a }
        if a.last!.isWhitespace || b.first!.isWhitespace { return a + b }
        if let c = b.first, ",.;:!?)'’".contains(c) { return a + b }
        return a + " " + b
    }
}

extension String {
    func trimmingLeadingWhitespace() -> String {
        String(drop(while: { $0.isWhitespace }))
    }
}
