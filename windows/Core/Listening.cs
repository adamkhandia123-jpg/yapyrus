using System.Text.RegularExpressions;

namespace Yapyrus;

public static class Wake
{
    /// What was said after the wake phrase, which may be nothing. Null if it wasn't said first.
    public static string? Rest(string heard, string phrase)
    {
        var wanted = Phrase.Parts(phrase);
        if (wanted.Length == 0) return null;
        var said = Regex.Matches(heard, @"[\p{L}\p{N}'’]+").ToList();
        if (said.Count > 1 && said[0].Value.ToLowerInvariant() is "hey" or "ok" or "okay") said.RemoveAt(0);
        if (said.Count < wanted.Length) return null;
        for (var i = 0; i < wanted.Length; i++) if (!Phrase.Alike(string.Concat(Phrase.Parts(said[i].Value)), wanted[i])) return null;
        var last = said[wanted.Length - 1];
        return heard[(last.Index + last.Length)..].Trim(' ', ',', '.', '!', '?', '-');
    }
}

/// Cuts a stream of sound into the short things people say, and drops the long ones.
public sealed class SpeechCutter
{
    const int Frame = 512, Longest = 8 * 16_000, Pause = 22;
    readonly List<float> spare = [], kept = [];
    int quiet, loud;
    float background = 0.003f;
    bool tooLong;

    /// Returns something just said, once there's a pause after it.
    public float[]? Hear(ReadOnlySpan<float> samples)
    {
        spare.AddRange(samples);
        float[]? said = null;
        var start = 0;
        for (; spare.Count - start >= Frame; start += Frame) said = Step(spare.GetRange(start, Frame)) ?? said;
        spare.RemoveRange(0, start);
        return said;
    }

    float[]? Step(List<float> frame)
    {
        float energy = 0;
        foreach (var s in frame) energy += s * s;
        var loudness = MathF.Sqrt(energy / Frame);
        var speaking = loudness > Math.Max(0.006f, background * 3);
        if (!speaking) background += (loudness - background) * 0.03f;
        kept.AddRange(frame);
        if (speaking) { loud++; quiet = 0; } else quiet++;
        if (loud == 0)
        {
            // A third of a second is kept, so the start of a word isn't lost.
            if (kept.Count > 5_600) kept.RemoveRange(0, kept.Count - 5_600);
            return null;
        }
        if (kept.Count > Longest) { kept.Clear(); tooLong = true; }
        if (quiet < Pause) return null;
        var said = tooLong || loud < 6 ? null : kept.ToArray();
        kept.Clear(); loud = quiet = 0; tooLong = false;
        return said;
    }
}

/// Finds two claps in a row, in sound at 16,000 samples a second.
public sealed class ClapDetector
{
    const int Frame = 128; // 8 milliseconds
    readonly List<float> spare = [];
    readonly float[] recent = new float[4];
    readonly List<(double Time, float Peak)> claps = [];
    (double Time, float Peak)? candidate;
    double now, restUntil;
    float background = 0.004f;

    /// True once, about a third of a second after the second clap, if there wasn't a third.
    public bool Hear(ReadOnlySpan<float> samples)
    {
        spare.AddRange(samples);
        var all = System.Runtime.InteropServices.CollectionsMarshal.AsSpan(spare);
        var heard = false;
        var start = 0;
        for (; all.Length - start >= Frame; start += Frame) heard |= Step(all.Slice(start, Frame));
        spare.RemoveRange(0, start);
        return heard;
    }

    bool Step(ReadOnlySpan<float> frame)
    {
        now += Frame / 16_000.0;
        float energy = 0, change = 0, last = frame[0];
        foreach (var s in frame) { energy += s * s; change += (s - last) * (s - last); last = s; }
        var loudness = MathF.Sqrt(energy / Frame);
        try
        {
            if (candidate is { } found)
            {
                candidate = (found.Time, Math.Max(found.Peak, loudness));
                // Speech and music carry on. A clap is nearly gone in a tenth of a second.
                if (now - found.Time > 0.1)
                {
                    candidate = null;
                    if (loudness < found.Peak * 0.16f) Add(found); else claps.Clear();
                }
            }
            else if (loudness > Math.Max(0.05f, background * 9) && loudness > recent.Max() * 3.2f && change > energy * 0.22f) candidate = (now, loudness);
            else if (claps.Count > 0 && now - claps[^1].Time > 0.12 && loudness > claps[^1].Peak * 0.3f) claps.Clear();

            if (claps.Count == 2 && candidate is null && now - claps[1].Time > 0.4)
            {
                claps.Clear();
                restUntil = now + 1.5;
                return true;
            }
            if (claps.Count > 0 && now - claps[^1].Time > 0.8) claps.Clear();
            return false;
        }
        finally
        {
            Array.Copy(recent, 1, recent, 0, 3);
            recent[3] = loudness;
            background += (loudness - background) * (loudness > background ? 0.01f : 0.05f);
        }
    }

    void Add((double Time, float Peak) clap)
    {
        if (clap.Time <= restUntil) return;
        if (claps.Count >= 2) { claps.Clear(); restUntil = clap.Time + 1; return; } // applause
        if (claps.Count > 0)
        {
            var gap = clap.Time - claps[^1].Time;
            if (gap is <= 0.14 or >= 0.75 || Math.Max(clap.Peak, claps[^1].Peak) >= Math.Min(clap.Peak, claps[^1].Peak) * 5) claps.Clear();
        }
        claps.Add(clap);
    }
}

public enum Mode { Idle, Listening, Transcribing, Answering }
public enum KeyAction { None, Toggle, Second, Send, Cancel }

/// Decides what each key press means. Pure logic, so it can be tested without a keyboard.
public sealed class KeyGesture
{
    public const int Enter = 0x0D, Escape = 0x1B;
    const double MaxTap = 0.5, DoubleTapGap = 0.4;
    double? downAt, lastTap;
    readonly HashSet<int> swallowed = [];

    /// `isTalkKey` is decided by the caller. `modifiers` is whether Ctrl, Alt, Shift or Win is held as well.
    public (KeyAction Action, bool Swallow) Handle(int key, bool down, bool isTalkKey, bool modifiers, bool clicked, double time, Mode mode)
    {
        if (isTalkKey)
        {
            if (down)
            {
                // Holding a key repeats it. Only the first press counts.
                downAt = modifiers ? double.NegativeInfinity : downAt ?? time;
                return (KeyAction.None, false);
            }
            var pressed = downAt;
            downAt = null;
            if (pressed is not { } at || time - at > MaxTap || clicked) return (KeyAction.None, false);
            // The first tap has already started listening, so a second one only changes where the words go.
            if (mode == Mode.Listening && lastTap is { } last && time - last <= DoubleTapGap) { lastTap = null; return (KeyAction.Second, false); }
            lastTap = time;
            return (KeyAction.Toggle, false);
        }
        if (!down) return (KeyAction.None, swallowed.Remove(key));
        if (downAt is not null) downAt = double.NegativeInfinity; // used with another key, so it isn't a tap
        if (swallowed.Contains(key)) return (KeyAction.None, true);
        if (mode == Mode.Idle || modifiers) return (KeyAction.None, false);
        if (key == Enter && mode != Mode.Answering) { swallowed.Add(key); return (KeyAction.Send, true); }
        if (key == Escape && mode != Mode.Transcribing) { swallowed.Add(key); return (KeyAction.Cancel, true); }
        return (KeyAction.None, false);
    }
}
