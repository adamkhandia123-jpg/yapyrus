# Contributing

`./install.sh` sets everything up the first time. After that, `./build.sh` rebuilds and reinstalls the app (quit Yapyrus first), and `swift test` runs the tests.

`/Applications/Yapyrus.app/Contents/MacOS/Yapyrus --transcribe a.wav` prints the text of a recording, which helps when working on speech.

## Where things are

| Part | Files |
|---|---|
| One dictation, from key tap to pasted text | `Dictation`, `TalkKey`, `KeyGesture`, `KeyListener`, `Recorder`, `Transcriber`, `Paster` |
| Changing the text | `TidyUp`, `Words`, `Rewriter` |
| "Papyrus, …" | `Command` understands it, `Windows` moves windows and presses buttons |
| The assistant | `Wake` and `Claps` listen for it, `SiriActions` lets Siri do it instead, `Assistant` sums up the day and speaks, `Rewriter` asks the model |
| What appears while you talk | `NotchGeometry` decides where, `NotchView` and `Overlays` draw it, `NotchPanel` shows it |
| The app's window | `MainView`, `Dock`, `HomePage`, `Pages`, `PrivacyPage`, `SettingsPage`, `Welcome` |
| Privacy | `Confinement`, `FileJob`, `History` |

`KeyGesture`, `Command`, `ClapDetector`, `SpeechCutter`, `Today`, `TidyUp`, `Words` and `Place` are plain logic with no system calls, so they're the easiest places to start and to test.

## Before you open a pull request

- Add a test for anything you fix or change in the logic.
- Include a picture or short recording for anything visible.
- `TidyUp` may only remove words, never add or change them.
- Keep the promises in [SECURITY.md](SECURITY.md). If a feature needs more access, open an issue first.
- Animations that run for a long time belong in Core Animation, so they cost nothing. See `Waveform` and `DotSky`.

## Good first ideas

- A new command: add it to `Command.fixed` and write a test
- Another style for `Overlays`
- Tidy-up for another language
