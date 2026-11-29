# Jarvis shared core (Rust)

`jarvis-core` is pure Rust: no FFI, no ONNX, no operating-system APIs. Phase 0 (W2) ports `Sources/JarvisCore` from Jarvis 1.1 and proves it behaves **exactly** like the Swift original. Jarvis 1.1 itself is unchanged; the Mac app doesn't use this code yet (that's the separate integration step).

```bash
cd core
cargo fmt --check
cargo clippy --all-targets -- -D warnings
cargo test                                          # 39 tests
cargo test --test golden_replay -- --nocapture      # parity summary
```

## What's here

| Rust | Ported from (1.1, unchanged) | Notes |
|---|---|---|
| `text::edit`, `TextEdit` | `TextDiff.swift` | grapheme clusters, canonical equivalence |
| `text::Transcript` | `Transcript.swift` | join rules on Swift `Character` semantics |
| `hotkey::HotkeyGesture` | `HotkeyGesture.swift` | time passed in, never read from a clock |
| `voice::wake_phrase` | `WakePhrase.swift` + `timeRange` (in `VoiceMatch.swift`) | ICU-faithful matching; UTF-16 position rule |
| `voice::stop_phrase` | `StopPhrase.swift` | ICU-faithful matching |
| `voice::voice_match` | `VoiceMatch.swift` | `f32` math in the same order, bit-identical |
| `voice::cancel_phrase` | **new** | "Cancel Jarvis" / "Stop Jarvis" cancel commands and routines; never in dictation |
| `unicode`, `icu` | — | Swift `Character` and ICU regex semantics |

**Not here yet:**
- **`jarvis-ffi`, the UniFFI wrapper:** added at the integration step, following `spikes/uniffi-swift/FINDINGS.md`.
- **The router and the `jarvis-route` tool:** W3.

## How parity is proven

1. **`tests/checks.rs`:** the 25 check functions of `JarvisCoreChecks/main.swift`, ported 1:1, with all **79** original assertions. Each function counts its assertions against the Swift original, and a table check confirms the total is 79.
2. **`tests/golden_replay.rs`:** replays `tests/golden/`, a recording of the **unchanged** Swift code made by `spikes/golden/`:
   - **Test run, sequential:** 103 recorded calls from the Swift test run, in order, with every stateful instance rebuilt step by step.
   - **Test run, assertion by assertion:** each of the **79** assertions (from 75 `expect` lines) replayed alone from fresh instances, using only its linked history, setup calls and inner calls.
   - **Extra cases:** **4,882** recorded calls, covering Unicode, mis-heard wake words, gestures, `timeRange` UTF-16 cases, ICU spaces and boundaries, and `trimSilence` thresholds.
   - **Exactness:** floats must be **bit-identical** (tolerance 0). Numbers are parsed from their recorded text, so there's no double rounding.

**Result: 0 mismatches.**

## Swift and ICU behaviour the port reproduces (found by the recording)

- **Characters:**
  - A character is an extended grapheme cluster.
  - Two characters are equal when canonically equivalent (`é` = `e` + U+0301).
  - `isWhitespace` and `isLetter` look at the cluster's **first** scalar.
- **Uppercasing:** each scalar's full uppercase mapping ("ß" → "SS").
- **`NSString` positions count UTF-16 code units.** `timeRange` places the name in an interim run by `UTF-16 offset ÷ UTF-16 length`. A character-count version gets 24 of the 48 interim cases wrong.
- **ICU `\s` is Unicode White_Space,** including U+000B and U+0085. It's the same set as Rust's `\s`. (Phase 0 had assumed the `[\t\n\f\r\p{Z}]` from ICU's docs; the recording proved otherwise.)
- **ICU `\b` differs from the Rust `regex` crate's:**
  - **At the position:** a combining mark or format character (e.g. U+200B) is never a boundary.
  - **Before the position:** the character is found by skipping back over such characters.
  - **Example 1:** `"\u{301}hey jarvis"` contains the wake phrase.
  - **Example 2:** `"so\u{200B}hey jarvis"` doesn't contain it.
  - **Fix:** the `regex` crate can't do this, so the wake and stop patterns are matched by hand (`icu.rs`), keeping the original alternation order and greediness.

**Known limit, not exercised by any recorded input:** ICU's full case folding of multi-character sequences (e.g. "ß" against "ss") inside the patterns. None of the patterns contain such sequences.

## Mutation testing: does the replay catch real porting mistakes?

Twelve plausible porting mistakes were introduced one at a time; **all 12 are caught**. The first round missed two, which showed gaps in the recorded data. Targeted cases were added to the extra recording; that's what exposed the ICU `\s` and `\b` behaviour above.

| # | Mistake | Caught by |
|---|---|---|
| 1 | `timeRange` counts characters, not UTF-16 | replay (24 mismatches) |
| 2 | no canonical equivalence | replay + unit tests |
| 3a, 3b | ICU `\b` without the mark/format rules | replay + unit tests |
| 4 | `trimSilence` threshold 0.12 → 0.13 | replay (1) |
| 5 | uppercasing maps one character only | replay + unit tests |
| 6 | hold threshold `<` → `<=` | replay (2) |
| 7 | Transcript punctuation set loses `’` | replay (25) |
| 8 | separators ASCII-only | unit tests |
| 9 | no fallback to the last wake occurrence | ported checks |
| 10 | noise floor at the 1/9 (or 1/11) percentile instead of 1/10 | replay (6 / 4) |
| 11 | tail default 2 → 3 | ported checks |
| 12 | stop phrase ignores "okay" | ported checks |
