# Murmur

Private dictation for Mac, in English. Tap a key, talk, press Enter, and your words are typed and sent in whatever app you're using.

Everything happens on your Mac. Murmur has no internet access, saves no audio, and forgets what you dictate after 20 minutes. Only notes you choose to save are kept.

![Your words appear in the notch as you speak](docs/notch.png)

## What it does

- **One tap to talk.** Tap right Option and speak. Enter pastes and sends, Option pastes only, Esc cancels.
- **Live words in the notch.** See what it heard while you're still talking. Works over full-screen apps. No notch? You get a floating pill instead.
- **Quick notes.** Double-tap right Option anywhere to save a note instead of pasting. Notes open in a small window that floats over full-screen apps.
- **Your words.** Teach it names, or say "my address" to type the whole thing.
- **Voice commands.** "Murmur, open Safari", "Murmur, search for train times", "Murmur, undo that".
- **Rewriting.** Select text and say "Murmur, make this shorter" or "translate this to French". Uses Apple's on-device model, so it needs macOS 26 or later with Apple Intelligence on.
- **Files.** Drop in a recording or video and get the text.
- **Tidy-up.** "Um, let's meet at 2, actually 3" becomes "Let's meet at 3". You can switch it off.
- **Fast.** A short sentence takes about 0.05 seconds to turn into text on an M4 Pro.
- **Dashboard.** Words, time saved, speaking speed, streak and top apps. If you used Spokenly, your past totals carry over.
- **20-minute history.** Copy something you said recently. It's kept in memory, not in a file.

![The dashboard, shown with sample numbers](docs/dashboard.png)

On a Mac without a notch:

![The floating pill](docs/pill.png)

## Install

You need a Mac with Apple silicon and macOS 14 or later.

### Download

1. Get **Murmur.dmg** from the [latest release](https://github.com/adamkhandia123-jpg/murmur/releases/latest). It's about 450 MB because the speech model is inside.
2. Open it and drag **Murmur** onto **Applications**.
3. Open Murmur from Applications. macOS will say it can't check the app, because it isn't notarised by Apple (that needs a paid developer account). Click **Done**.
4. Go to **System Settings > Privacy & Security**, scroll down, and click **Open Anyway** next to Murmur. Only do this if you downloaded it from this page.

Then [finish setting up](#finish-setting-up).

### Build it yourself

This needs Xcode 26 or later and about 3 GB of free space. macOS shows no warning, because the app is made on your Mac.

```bash
git clone https://github.com/adamkhandia123-jpg/murmur.git
cd murmur
./install.sh
```

The installer downloads the speech model once (about 460 MB), checks it, builds the app and puts it in Applications.

### Finish setting up

In Murmur's window:

1. **Microphone:** click **Allow**.
2. **Accessibility:** click **Allow…**, then switch on **Murmur** in the list. macOS needs this for Murmur to notice the Option and Enter keys and to paste for you.
3. Click in any text box, tap **right Option**, say something and press **Enter**.

### Let an AI agent install it

Paste this into Claude Code or another coding agent on your Mac:

```text
Install Murmur, a private dictation app for Mac, by building it from https://github.com/adamkhandia123-jpg/murmur

1. Read README.md, install.sh and build.sh first, and tell me in plain English what they will do.
2. Check my Mac has Apple silicon, macOS 14 or later, Xcode 26 or later, and 3 GB free. If something is missing, tell me how to get it and stop.
3. Clone the repository into a folder I choose and run ./install.sh. It downloads a speech model of about 460 MB.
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
- No reading your Documents, Desktop, Downloads, Pictures, Mail or Messages. To transcribe a file you pick, it starts a second copy of itself that can read only that file.
- No running other programs itself. "Open Safari" asks macOS to do it.
- Ordinary keys are only visible to it during a dictation. Outside one, it sees modifier keys such as Option, and a count of key presses, not which keys.

See [Confinement.swift](Sources/Murmur/Confinement.swift), or check for yourself:

```bash
/Applications/Murmur.app/Contents/MacOS/Murmur --check-access
```

It keeps a few small files in `~/Library/Application Support/Murmur`: word counts with the date, length and app of each dictation, and daily totals from Spokenly if you used it. Neither contains what you said. Notes and your words are saved there too, in `notes.json` and `words.json`, until you delete them.

## Uninstall

Quit Murmur, then delete `/Applications/Murmur.app`, `~/Library/Application Support/Murmur` and `~/Library/Caches/local.murmur.app`.

## Contributing

Bug reports and pull requests are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md).

## Credits

- Speech recognition: [FluidAudio](https://github.com/FluidInference/FluidAudio) (Apache 2.0).
- Speech model: [Parakeet TDT 0.6B v2](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v2) by NVIDIA, [converted for Mac](https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v2-coreml) by FluidInference (CC BY 4.0). It isn't part of this repository.

Murmur is released under the [MIT licence](LICENSE). It isn't affiliated with Apple, Nothing, Spokenly or any other company.
