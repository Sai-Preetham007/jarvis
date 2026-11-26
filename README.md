# Jarvis

**Free, offline, streaming voice dictation for macOS.** Hold a key, talk, and the words appear
*while you're speaking*, correcting themselves as you go. It works the same way as Claude
Code's voice dictation, but in every app, with no subscription, account, API key or internet.

- **Streaming (real-time) transcription.** Interim results show up as you talk and are
  rewritten in place until they're final.
- **Hold to talk** (push-to-talk): hold **Right ⌥ Option**, speak, then release.
- **Tap to toggle:** tap Right ⌥ once to start and tap again to stop.
- **"Hey Jarvis" wake word:** say *"Hey Jarvis, …"* and whatever follows is typed. Say
  **"Stop Jarvis"** or **"Thanks Jarvis"** to finish (the phrase isn't typed), or just stop
  talking. It ends after the silence time set in Settings (default 3 s).
- **Types into any app:** Terminal, Claude Code, VS Code, browsers, Slack, Notes and so on.
- **Fully on-device:** Apple's `SpeechAnalyzer` + `DictationTranscriber` (macOS 26+), with
  automatic punctuation and no time limit.
- **Menu-bar app:** a mic icon (red while listening) and a floating level meter with the live
  transcript.
- **Zero dependencies:** plain Swift, AppKit and SwiftUI. It builds with just the Xcode
  Command Line Tools.

## Requirements

- macOS 26 (Tahoe) or later, Apple silicon recommended
- Xcode Command Line Tools (`xcode-select --install`). The full Xcode app isn't needed.

## Install

```sh
git clone <this repo> jarvis && cd jarvis
make cert      # one time: local code-signing cert so macOS remembers permissions
make install   # builds, copies to /Applications, launches
```

On first launch, grant three permissions (Jarvis → **Settings…** shows their status):

| Permission | Why |
|---|---|
| Microphone | to hear you |
| Speech Recognition | Apple's on-device recognizer |
| Accessibility | to see the hotkey system-wide and type into other apps |

The first time, macOS downloads the on-device speech model for your language once (free,
from Apple). After that, Jarvis works with Wi-Fi off.

## Use

| Action | What happens |
|---|---|
| **Hold** Right ⌥ (> 0.3 s) | records while held; release stops and finalizes |
| **Tap** Right ⌥ | starts recording (hands-free); tap again to stop |
| Right ⌥ + another key | treated as a normal ⌥ shortcut; dictation is cancelled |
| Say **"Hey Jarvis, …"** | starts dictation hands-free |
| Say **"Stop Jarvis"** / **"Thanks Jarvis"** | ends dictation now; the phrase isn't typed (works in hotkey mode too) |
| Stay quiet | voice-started dictation ends after the silence time (Settings: 2–12 s, default 3 s) |
| Menu-bar mic → Start/Stop | same as tapping |

**Menu-bar icon:** 🎤 idle · 〰️ listening for "Hey Jarvis" · 🔴 dictating.

**About the wake word:** to hear "Hey Jarvis", the mic stays on while Jarvis runs, so macOS
shows its orange mic dot. Audio is processed on-device and nothing is typed until the
phrase is heard. Turn it off in Settings → *Say "Hey Jarvis" to start*.

**Settings:** hotkey (Right ⌥ / Right ⌘ / Right ⌃ / fn), insert mode, language
(`en_US`, `en_IN`, `en_GB`, …), sounds, overlay, launch at login.

**Insert modes**
- *Live typing* (default): streams text into the focused app and fixes it in place with the
  minimal backspaces.
- *Paste when done*: pastes the final text through the clipboard once you stop (then restores
  your clipboard). Use this for apps that handle synthetic typing badly.

## Develop

```sh
make test     # unit checks for diffing / transcript / hotkey logic
make run      # build + launch from ./build
build/Jarvis.app/Contents/MacOS/Jarvis --transcribe-file speech.aiff   # test streaming without a mic
```

Make a test file with `say -o speech.aiff "hello jarvis, this is a test"`. The debug mode
prints each interim (`~`) and final (`✓`) result with timestamps.

```
Sources/
  JarvisCore/            pure logic (tested)
    TextDiff.swift         minimal backspace+type edit → live self-correction
    Transcript.swift       volatile vs final result assembly
    HotkeyGesture.swift    tap-to-toggle vs hold-to-talk state machine
    WakePhrase.swift       "Hey Jarvis" detection + text after it
  Jarvis/                the app
    SpeechEngine.swift     SpeechAnalyzer + DictationTranscriber streaming
    AudioCapture.swift     AVAudioEngine mic tap → recognizer format
    HotkeyMonitor.swift    global modifier-key monitor
    TextInjector.swift     CGEvent typing / clipboard paste
    DictationController.swift  wires it all together
    OverlayPanel.swift, SettingsView.swift, Settings.swift, Permissions.swift, main.swift
  JarvisCoreChecks/      `make test` runner
```

## How it works

1. Holding the hotkey starts `AVAudioEngine`. Mic audio is converted to the model's format
   and streamed to `SpeechAnalyzer` in ~20 ms chunks.
2. `DictationTranscriber` (with `volatileResults`) sends back a best guess for the words
   so far, many times a second, and later a **final** result.
3. `Transcript` keeps finalized text plus the current volatile guess.
4. `TextDiff` compares that to what has already been typed and sends only the needed
   backspaces and characters. That's why "hello word" turns into "hello world" in place.

## Troubleshooting

- **Hotkey does nothing:** check Accessibility in System Settings → Privacy & Security. After
  a rebuild *without* `make cert`, remove Jarvis there and add it again.
- **"fn" hotkey opens the emoji picker:** set System Settings → Keyboard → "Press 🌐 key to"
  → *Do Nothing*, or use Right ⌥.
- **Some app ignores typed text:** switch Insert mode to *Paste when done*.
- **Reset all permissions:** `make uninstall`.

## License

MIT
