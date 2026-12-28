# Contributing

## Run it

- `./install.sh` sets everything up the first time.
- `./build.sh` rebuilds and reinstalls the app. Quit Murmur first.
- `swift test` runs the tests.

## Useful commands

Run these with `/Applications/Murmur.app/Contents/MacOS/Murmur`:

| Option | What it does |
|---|---|
| `--transcribe a.wav` | Prints the text of a recording |
| `--live a.wav` | Replays a recording as if it were being spoken, and times the live words |
| `--demo` | Plays the notch invisibly and reports late frames |
| `--dashboard-picture out.png` | Draws the dashboard with sample numbers |
| `--check-access` | Shows what the app is blocked from |

## Where things are

- `Dictation.swift` runs one dictation from key tap to pasted text.
- `KeyGesture.swift` decides what each key means. It has no system calls, so test changes there.
- `TidyUp.swift` cleans up the text. It may only remove words, never add or change them.
- `NotchView.swift` and `Waveform.swift` draw the notch.
- `Confinement.swift` is the privacy lock.

## Before you open a pull request

- Add a test for anything you fix or change in the logic.
- Include a picture for anything visible.
- Keep the privacy promises in the README: no network, no saved audio, no saved words. Open an issue first if a feature would need more access.

## Good first ideas

- More tidy-up cases, or another language
- Choosing the shortcut key
- Names and words to always spell a certain way
