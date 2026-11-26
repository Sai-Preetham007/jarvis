/// The keystrokes needed to turn text already typed on screen into new text:
/// press Backspace `backspaces` times, then type `insert`.
public struct TextEdit: Equatable, Sendable {
    public let backspaces: Int
    public let insert: String

    public init(backspaces: Int, insert: String) {
        self.backspaces = backspaces
        self.insert = insert
    }

    public var isEmpty: Bool { backspaces == 0 && insert.isEmpty }
}

public enum TextDiff {
    /// Smallest "delete the tail, retype the tail" edit from `old` to `new`.
    ///
    /// This is what makes live dictation self-correct: when the recognizer revises
    /// "hello word" into "hello world", we send 1 backspace and type "ld"
    /// instead of retyping everything.
    ///
    /// Works on `Character`s (grapheme clusters) because one Backspace deletes one
    /// user-visible character, including emoji and accented letters.
    public static func edit(from old: String, to new: String) -> TextEdit {
        let o = Array(old)
        let n = Array(new)
        var i = 0
        while i < o.count, i < n.count, o[i] == n[i] { i += 1 }
        return TextEdit(backspaces: o.count - i, insert: String(n[i...]))
    }
}
