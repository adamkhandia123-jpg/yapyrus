# Murmur

Private dictation for Mac. Tap a key, talk, press Enter, and your words are typed and sent in whatever app you're using.

Everything happens on your Mac. Murmur has no internet access, saves no audio, and forgets what you dictate after 20 minutes. Only notes you choose to save are kept.

![Your words appear in the notch as you speak](docs/notch.png)

## What it does

- **One tap to talk.** Tap right Option and speak. Enter pastes and sends, Option pastes only, Esc cancels.
- **Live words in the notch.** See what it heard while you're still talking. Works over full-screen apps.
- **Quick notes.** Double-tap right Option anywhere to save a note instead of pasting. Notes open in a small window that floats over full-screen apps.
- **Tidy-up.** "Um, let's meet at 2, actually 3" becomes "Let's meet at 3". English only, and you can switch it off.
- **Fast.** A short sentence takes about 0.05 seconds to turn into text on an M4 Pro.
- **Dashboard.** Words, time saved, speaking speed, streak and top apps. If you used Spokenly, your past totals carry over.
- **20-minute history.** Copy something you said recently. It's kept in memory, not in a file.

![The dashboard, shown with sample numbers](docs/dashboard.png)

## Install

You need a Mac with Apple silicon (M1 or later), macOS 14 or later, Xcode 26 or later, and about 3 GB of free space.

```bash
git clone https://github.com/adamkhandia123-jpg/murmur.git
cd murmur
./install.sh
```

The installer downloads the speech model once (about 630 MB), checks it, builds the app and puts it in Applications.

Then finish setting up in Murmur's window:

1. **Microphone:** click **Allow**.
2. **Accessibility:** click **Allow…**, then switch on **Murmur** in the list. macOS needs this for Murmur to notice the Option and Enter keys and to paste for you.
3. Click in any text box, tap **right Option**, say something and press **Enter**.

### Let an AI agent install it

Paste this into Claude Code or another coding agent on your Mac:

```text
Install Murmur, a private dictation app for Mac, from https://github.com/adamkhandia123-jpg/murmur

1. Read README.md, install.sh and build.sh first, and tell me in plain English what they will do.
2. Check my Mac has Apple silicon, macOS 14 or later, Xcode 26 or later, and 3 GB free. If something is missing, tell me how to get it and stop.
3. Clone the repository into a folder I choose and run ./install.sh. It downloads a speech model of about 630 MB.
4. When it finishes, tell me how to switch on Microphone and Accessibility for Murmur in System Settings. Don't change those settings yourself.
5. Ask me to test it: click in a text box, tap right Option, speak, press Enter. If it doesn't work, use the Troubleshooting section of README.md.

Don't use sudo, and don't turn off any macOS protection.
```

## Troubleshooting

| Problem | Fix |
|---|---|
| Tapping Option does nothing | In System Settings > Privacy & Security > Accessibility, switch Murmur off and on again. |
| It stopped working after a rebuild | Without an Apple Development certificate, macOS treats each build as a new app. Remove Murmur from the Accessibility list, open it again and allow it. |
| Two apps start recording | Another dictation app uses the same key. Quit it or change its key. |
| The speech model didn't load | Run `./install.sh` again. |

## Privacy

Murmur locks itself down when it starts, and macOS enforces it until Murmur quits:

- No internet connections.
- No reading your Documents, Desktop, Downloads, Pictures, Mail or Messages.
- No starting other programs.
- Ordinary keys are only visible to it during a dictation. Outside one, it sees modifier keys such as Option, and a count of key presses, not which keys.

See [Confinement.swift](Sources/Murmur/Confinement.swift), or check for yourself:

```bash
/Applications/Murmur.app/Contents/MacOS/Murmur --check-access
```

It keeps two small files in `~/Library/Application Support/Murmur`: word counts with the date, length and app of each dictation, and daily totals from Spokenly if you used it. Neither contains what you said. If you save notes, they're in `notes.json` in the same folder until you delete them.

## Uninstall

Quit Murmur, then delete `/Applications/Murmur.app`, `~/Library/Application Support/Murmur` and `~/Library/Caches/local.murmur.app`.

## Contributing

Bug reports and pull requests are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md).

## Credits

- Speech recognition: [FluidAudio](https://github.com/FluidInference/FluidAudio) (Apache 2.0).
- Speech model: [Parakeet Ultra](https://huggingface.co/moondream/parakeet-ultra) by Moondream, based on NVIDIA Parakeet and [converted for Mac](https://huggingface.co/FluidInference/parakeet-ultra-coreml) by FluidInference (CC BY 4.0). It is downloaded separately and isn't part of this repository.

Murmur is released under the [MIT licence](LICENSE). It isn't affiliated with Apple, Nothing, Spokenly or any other company.
