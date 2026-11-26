import Foundation

/// Math for "only my voice": comparing speaker embeddings (voiceprints).
///
/// A speaker-embedding model turns a short clip of speech into a vector. Clips of
/// the same person point in similar directions, so cosine similarity near 1 means
/// "same voice" and near 0 means "someone else".
public enum VoiceMatch {
    public static func normalized(_ v: [Float]) -> [Float] {
        let n = v.reduce(0) { $0 + $1 * $1 }.squareRoot()
        return n > 0 ? v.map { $0 / n } : v
    }

    public static func cosine(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count, !a.isEmpty else { return 0 }
        var dot: Float = 0, na: Float = 0, nb: Float = 0
        for i in a.indices {
            dot += a[i] * b[i]
            na += a[i] * a[i]
            nb += b[i] * b[i]
        }
        let d = (na * nb).squareRoot()
        return d > 0 ? dot / d : 0
    }

    /// Average direction of several enrollment voiceprints.
    public static func centroid(_ vs: [[Float]]) -> [Float] {
        guard let dim = vs.first?.count else { return [] }
        var sum = [Float](repeating: 0, count: dim)
        for v in vs.map(normalized) where v.count == dim {
            for i in 0..<dim { sum[i] += v[i] }
        }
        return normalized(sum)
    }

    /// Cuts leading and trailing silence, so the voiceprint is made from speech only.
    /// Returns [] if there's no clear speech.
    public static func trimSilence(_ s: [Float], sampleRate: Double, pad: Double = 0.08) -> [Float] {
        let frame = max(1, Int(sampleRate * 0.02))
        guard s.count >= frame else { return [] }
        let rms: [Float] = stride(from: 0, to: s.count - frame + 1, by: frame).map { start in
            var sum: Float = 0
            for i in start..<(start + frame) { sum += s[i] * s[i] }
            return (sum / Float(frame)).squareRoot()
        }
        let sorted = rms.sorted()
        let floor = sorted[sorted.count / 10]   // quietest 10% ≈ background noise
        let peak = sorted[sorted.count - 1]
        guard peak > 0.005, peak > floor * 4 else { return [] } // nothing louder than the room
        let threshold = max(floor * 3, peak * 0.12)
        guard let first = rms.firstIndex(where: { $0 > threshold }),
              let last = rms.lastIndex(where: { $0 > threshold }) else { return [] }
        let p = Int(pad * sampleRate)
        let a = max(0, first * frame - p)
        let b = min(s.count, (last + 1) * frame + p)
        return Array(s[a..<b])
    }
}

/// A recognized word with where it was spoken on the audio timeline (seconds).
public struct TimedWord: Equatable, Sendable {
    public let text: String
    public let start: Double
    public let end: Double

    public init(text: String, start: Double, end: Double) {
        self.text = text
        self.start = start
        self.end = end
    }
}

extension WakePhrase {
    static let namePattern = try! NSRegularExpression(pattern: #"jarvis|jarvas|jervis|jarvi"#, options: [.caseInsensitive])

    /// Where "Hey Jarvis" was spoken, so exactly that audio can be checked against the
    /// owner's voiceprint.
    ///
    /// Final results time every word, so the greeting + name are used directly.
    /// Interim results come as one run spanning everything heard so far; then the
    /// end of the name is placed by its position in the text, and the phrase is
    /// taken as the `window` seconds before it.
    public static func timeRange(in words: [TimedWord], window: Double = 1.1) -> (start: Double, end: Double)? {
        func norm(_ s: String) -> String { s.lowercased().filter { $0.isLetter } }
        let greetings: Set = ["hey", "hi", "hay", "ok", "okay"]
        guard let j = words.lastIndex(where: { w in
            namePattern.firstMatch(in: w.text, range: NSRange(w.text.startIndex..., in: w.text)) != nil
        }) else { return nil }
        let run = words[j]
        let isOneWord = run.text.split(whereSeparator: { $0.isWhitespace }).count == 1

        if !isOneWord {
            let ns = run.text as NSString
            let matches = namePattern.matches(in: run.text, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last, ns.length > 0 else { return nil }
            let fraction = Double(last.range.location + last.range.length) / Double(ns.length)
            let end = run.start + (run.end - run.start) * fraction
            return (max(run.start, end - window), end)
        }
        if j > 0, greetings.contains(norm(words[j - 1].text)), run.start - words[j - 1].end < 1.0 {
            return (words[j - 1].start, run.end)
        }
        // Punctuation runs ("," at 0.96–0.96) may sit between greeting and name.
        if j > 1, norm(words[j - 1].text).isEmpty, greetings.contains(norm(words[j - 2].text)) {
            return (words[j - 2].start, run.end)
        }
        return (max(0, run.start - 0.6), run.end)
    }
}
