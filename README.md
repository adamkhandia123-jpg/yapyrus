<p align="center"><img src="docs/icon.png" width="128" alt=""></p>
<h1 align="center">Yapyrus</h1>
<p align="center">Talk, and your Mac types. Private, offline and open source.</p>

![Your words appear in the notch as you speak](docs/notch.png)

Tap right Option, or another key you choose, then talk and press Enter. Your words land in whatever app you're using. You can also run your Mac by voice: "Papyrus, put Safari on the left and Notes on the right."

Everything happens on your Mac. Yapyrus can't reach the internet, never saves your voice, and forgets what you said after 20 minutes. [You can check that yourself.](#dont-take-our-word-for-it)

![The home page, shown with sample numbers](docs/dashboard.png)

## What it does

**Typing by voice**
- Live words while you talk, in the notch, a pill, a bottom bar, beside your cursor, a corner orb, or around the screen's edge. It opens on the display you're using.
- Tidies as it goes: "Um, let's meet at 2, actually 3" becomes "Let's meet at 3".
- Your own words: fix a name it gets wrong, or say "my address" to type the whole thing.
- Quick notes: double-tap the key anywhere. Copy them all as Markdown.
- Turns recordings and videos into text.

**Running your Mac by voice.** Start with "Papyrus":

| Say | What happens |
|---|---|
| "put Safari on the left and Notes on the right" | Arranges windows |
| "move this to my other screen", "make this window bigger" | Moves the one you're using |
| "click Send", "scroll down" | Presses a button by its name, or scrolls |
| "make this shorter", "translate this to French" | Rewrites the text you've selected |
| "run Morning Lights" | Runs your own shortcut from Apple's Shortcuts app |
| "open Safari", "search for train times", "undo that", "volume down" | Just that |

**An assistant that answers out loud.** Ask it anything, or say "Wake up, daddy's home" for an update on your day: the time, what's left in your calendar, reminders, and what you've been up to. Wake it however you like:
- "Siri, wake Yapyrus". Siri does the listening, so Yapyrus's microphone stays off until then.
- Your key, tapped twice.
- Your own wake words, or two claps. These keep the microphone on, so they're off unless you choose them.

**Make it yours.** Choose the key, what two taps do, and what to call it ("Jarvis, open Safari"). Make commands of your own: "movie time" can open TV and fill the screen.

**Your choice of models**
- Speech: English, or 25 European languages.
- Rewriting and answers: Apple's built-in model, or any model you run in [LM Studio](https://lmstudio.ai) or [Ollama](https://ollama.com).

## Install

You need a Mac with Apple silicon and macOS 14 or later. Rewriting and answers with Apple's model need macOS 26 with Apple Intelligence.

### Download

1. [**Download Yapyrus**](https://github.com/adamkhandia123-jpg/yapyrus/releases/latest/download/Yapyrus.dmg). It's about 460 MB because the speech model is inside.
2. Open it, and drag **Yapyrus** onto **Applications**.
3. Open Yapyrus. macOS will say it can't check it, because it isn't notarised by Apple (that needs a paid developer account). Click **Done**, go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**. Only do this if you downloaded it from this page.

That's the fiddly part over. Yapyrus shows you the two switches it needs, points to them on screen, and you're talking.

### On Windows

There's a [Windows version](windows/README.md) too, without the parts only a Mac can do.

### Or build it yourself

This needs Xcode 26 or later and about 3 GB of free space. macOS shows no warning, because the app is made on your Mac.

```bash
git clone https://github.com/adamkhandia123-jpg/yapyrus.git
cd yapyrus
./install.sh
```

Add `--languages` for the 25-language model, another 630 MB. If you used the download instead, `./install.sh --languages-only` adds that model without building anything.

### Or let an AI agent do it

Paste this into Claude Code or another coding agent on your Mac:

```text
Install Yapyrus, a private dictation app for Mac, by building it from https://github.com/adamkhandia123-jpg/yapyrus

1. Read README.md, SECURITY.md, install.sh and build.sh first. Tell me in plain English what they will do, and whether you see anything that worries you.
2. Check my Mac has Apple silicon, macOS 14 or later, Xcode 26 or later, and 3 GB free. If something is missing, tell me how to get it and stop.
3. Clone the repository into a folder I choose and run ./install.sh. It downloads a speech model of about 460 MB.
4. When it finishes, tell me to follow the welcome in the app. Don't change Microphone or Accessibility settings yourself.
5. If something doesn't work, use the Troubleshooting section of README.md.

Don't use sudo, and don't turn off any macOS protection.
```

## Don't take our word for it

- **Watch it be refused.** The Privacy page in the app tries to open your photos, documents, messages and the internet in front of you, and shows macOS blocking each one.
- **Read the part that matters.** [SECURITY.md](SECURITY.md) says exactly which files to look at. The lock itself is one [short file](Sources/Yapyrus/Confinement.swift).
- **See the code you're running.** The Privacy page links to the version your copy says it was built from. To be certain, build it yourself.
- **Ask an AI to look for trouble.** There's a prompt for that in [SECURITY.md](SECURITY.md#ask-an-ai-to-check).

## Troubleshooting

| Problem | Fix |
|---|---|
| It says to move it to Applications first | You opened it inside the download window. Drag it onto Applications, then open it from there. |
| It isn't there after a restart | Turn on Settings > Open when I log in. |
| Tapping Option does nothing | In System Settings > Privacy & Security > Accessibility, switch Yapyrus off and on again. |
| It stopped working after an update | Without an Apple developer certificate, macOS treats each version as a new app. Remove Yapyrus from the Accessibility list, open it again and allow it. |
| Something else opens when you tap the key | Settings > Your key shows which app it is. For Claude, go to its Settings > Desktop app and turn off **Quick access shortcut**. Or choose a different key in Yapyrus. |
| "By your cursor" appears somewhere else | Some apps don't share where the text cursor is, so it uses the notch or pill. |
| Siri doesn't know Yapyrus | Open Yapyrus once, wait a minute, and check it appears in the Shortcuts app. Siri has to be switched on in System Settings. |
| Clapping doesn't wake it | Clap sharply, about a third of a second apart, near the Mac. It uses the Mac's own microphone, not a headset's. |
| LM Studio isn't found | In LM Studio, open Developer and start the local server. |

## Uninstall

Quit Yapyrus, then delete `/Applications/Yapyrus.app`, `~/Library/Application Support/Yapyrus` and `~/Library/Caches/local.yapyrus.app`.

## Contributing

Bug reports, ideas and pull requests are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) has a map of the code and some good first ideas.

## Credits

Speech recognition is by [FluidAudio](https://github.com/FluidInference/FluidAudio) (Apache 2.0), using [Parakeet](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v2) by NVIDIA and [Parakeet Ultra](https://huggingface.co/moondream/parakeet-ultra) by Moondream (both CC BY 4.0). Details are in [THIRD-PARTY.md](THIRD-PARTY.md).

Yapyrus is released under the [MIT licence](LICENSE). It isn't affiliated with Apple, Nothing, Spokenly or any other company.
