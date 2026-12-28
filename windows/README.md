# Yapyrus for Windows

The Windows version of [Yapyrus](../README.md). Tap right Ctrl, talk, and press Enter. Your words land in whatever app you're using, and nothing you say leaves your PC.

## Install

You need Windows 10 (version 1809) or later on a 64-bit PC, about 1 GB of space, and 8 GB of memory or more. It uses about 1 GB of memory while it's open, because the speech model stays ready.

1. Download [**Yapyrus-Setup.exe**](https://github.com/adamkhandia123-jpg/yapyrus/releases/latest/download/Yapyrus-Setup.exe) and open it. It's large because the speech model is inside.
2. Windows may say it protected your PC, because the app isn't signed (that needs a paid certificate). Click **More info**, then **Run anyway**. Only do this if you downloaded it from this page.
3. Follow the welcome. It checks your microphone and lets you try it.

It installs for you alone, and never asks for an administrator. To remove it, go to **Settings > Apps > Installed apps**. Your notes and settings stay in `%LOCALAPPDATA%\Yapyrus` until you delete that folder.

## What's different from the Mac version

| | Mac | Windows |
|---|---|---|
| Talk key | Right Option | Right Ctrl |
| Where it appears | Notch, pill, bottom bar, by your cursor, orb, screen edge | The same, without the notch |
| Waking it | Siri, your key, your words, claps | Your key, your words, claps |
| Rewriting and answers | Apple's model, LM Studio or Ollama | LM Studio or Ollama |
| Languages | English, or 25 European languages | English |
| Spoken update | Includes your calendar and reminders | Time, words, notes and battery |
| Locked out of your files and the internet | Yes, macOS enforces it | No. Windows doesn't offer an app like this a way to do that to itself |

That last row matters. On a Mac you can watch the system refuse. On Windows you're relying on the code, so [read it](../SECURITY.md#on-windows), or build it yourself.

## Troubleshooting

| Problem | Fix |
|---|---|
| It can't hear you | Settings > Privacy & security > Microphone, and turn on **Let desktop apps access your microphone**. |
| It won't type into one app | If that app was opened as an administrator, Windows blocks other apps from typing into it. Your words are still in **Last 20 minutes** on the home page. |
| Your keyboard has no right Ctrl | Choose another key in Settings. On first run, click **Skip for now** to get there. |
| "By your cursor" appears at the top instead | Many apps don't share where the text cursor is, so it uses the pill. |

## Build it yourself

You need the [.NET 10 SDK](https://dotnet.microsoft.com/download).

```powershell
git clone https://github.com/adamkhandia123-jpg/yapyrus.git
cd yapyrus
.\windows\build.ps1
```

That downloads the speech model, checks it, and builds the app into `windows\out\Yapyrus`.

| Folder | What's in it |
|---|---|
| `Core` | Understanding what was said: tidying, commands, words, statistics. No Windows code, so it also builds and tests on a Mac or Linux |
| `App/System` | The keyboard, microphone, pasting, windows and voice |
| `App/Ui` | Every screen |
| `Tests` | Tests for `Core` |
| `Checks` | Tries the real app on a real desktop: presses the key, "speaks", and reads what lands in Notepad |
| `Pictures` | Draws every screen to a file |
