# Is this safe?

Yapyrus can hear your microphone and press keys for you, so you should be careful about it. This page says what it can do, what it can't, and how to check.

## What it can do

| Permission | Why |
|---|---|
| Microphone | To hear you while you're dictating, or testing the microphone in the welcome. If you choose to wake it with your own words or claps, it stays on to listen for them, except when your Mac is locked or its display is asleep. That's off unless you switch it on. Waking it with Siri or the keyboard keeps the microphone off. |
| Accessibility | To notice Option and Enter, find your text cursor, paste, move windows and press the buttons you name |

Accessibility is a powerful permission. macOS doesn't offer a smaller one that would work, so the limits below are in the code.

Calendar and reminders are only asked for if you add them to your spoken update.

The last page of the welcome offers to open it when you log in. You can turn that off there or in Settings.

## What macOS stops it doing

When Yapyrus opens, it puts itself in a sandbox before it does anything else. macOS enforces it, and nothing in the app can undo it until it quits.

- No internet. The only connections allowed are to ports 1234 (LM Studio) and 11434 (Ollama) on your own Mac.
- No reading your Documents, Desktop, Downloads, Pictures, Mail, Messages, keys or other apps' settings.
- No running other programs itself. "Open Safari" asks macOS to do it.

Two things to know:

- "Search for" opens your browser, which does use the internet.
- To transcribe a file, Yapyrus starts a second copy of itself. That copy can read only the file you picked, and quits when it's done.

## What it saves

Everything is in `~/Library/Application Support/Yapyrus`:

| File | Contents |
|---|---|
| `dictations.jsonl` | The date, length, word count and app of each dictation. Not the words. |
| `spokenly-days.json` | Daily totals, if you used Spokenly |
| `notes.json`, `words.json` | Notes and words you chose to save |

What you dictate is kept in memory for 20 minutes. Sound is never written to a file. When waiting to be woken, what it hears is checked on your Mac for the wake words or claps, then thrown away. There is no tracking of any kind.

## Check it yourself

| Read this | To see |
|---|---|
| [Confinement.swift](Sources/Yapyrus/Confinement.swift) | The sandbox rules |
| [main.swift](Sources/Yapyrus/main.swift) | That the sandbox starts first |
| [KeyListener.swift](Sources/Yapyrus/KeyListener.swift) | That ordinary keys are only visible during a dictation |
| [Recorder.swift](Sources/Yapyrus/Recorder.swift) | That sound stays in memory |
| [Wake.swift](Sources/Yapyrus/Wake.swift) | When it listens to be woken, and that it keeps nothing |
| [StatsLog.swift](Sources/Yapyrus/StatsLog.swift) | What is saved about each dictation |
| [Rewriter.swift](Sources/Yapyrus/Rewriter.swift) | The only code that uses a network |

Or run these:

```bash
# Tries to reach private things, and prints what macOS said
/Applications/Yapyrus.app/Contents/MacOS/Yapyrus --check-access

# Lists every network connection it has open
lsof -nP -i -a -c Yapyrus

# Finds every mention of networking in the code
grep -rnE "URLSession|URLRequest|socket\(|http" Sources
```

## On Windows

The Windows version works differently, and you should know how:

- **There's no sandbox.** Windows doesn't offer an app like this a way to lock itself out of your files or the internet. Yapyrus doesn't open either, but it's the code that promises that, not Windows.
- **It can see every key you press.** Windows can only show an app all keys or none. [Keyboard.cs](windows/App/System/Keyboard.cs) looks for its own key, Enter and Esc, and uses the rest only to tell a shortcut from a tap. Nothing typed is stored, logged or passed on.
- **It borrows your clipboard.** To paste, it puts your words there for a moment, then puts back what you had. It asks Windows to leave them out of clipboard history.
- **It only uses the network to reach LM Studio or Ollama on your own PC**, in [Assistant.cs](windows/Core/Assistant.cs). The Privacy page counts its connections to other computers as Windows sees them, which should always be 0.
- **It never runs as an administrator**, and doesn't ask to.

| Read this | To see |
|---|---|
| [Keyboard.cs](windows/App/System/Keyboard.cs) | Which keys it looks at |
| [Sound.cs](windows/App/System/Sound.cs) | That sound stays in memory |
| [Paster.cs](windows/App/System/Paster.cs) | How it pastes, and restores your clipboard |
| [Store.cs](windows/Core/Store.cs) | Everything it saves, in `%LOCALAPPDATA%\Yapyrus` |

## Ask an AI to check

Paste this into Claude Code or another coding agent:

```text
Review https://github.com/adamkhandia123-jpg/yapyrus as a sceptical security reviewer. Read all of Sources/, install.sh, build.sh and Package.swift. If I use Windows, read all of windows/ instead.
Answer in plain English:
1. Could it send my voice, words, keystrokes or files anywhere? Check the sandbox rules, and anything that gets around them.
2. Does it record or log keys outside a dictation?
3. Does it run or download anything it shouldn't?
4. Is anything in SECURITY.md untrue?
Quote the file and line for each answer. Don't run the code.
```

## Report a problem

Please open an issue. If it could put people at risk, say only that you've found something and leave out the details, and we'll arrange a private way to share them.
