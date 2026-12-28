using System.Text.RegularExpressions;

namespace Yapyrus;

public enum Place { Left, Right, Top, Bottom, TopLeft, TopRight, BottomLeft, BottomRight, Full, Centre, Bigger, Smaller, NextScreen, Away }
public enum Press { SelectAll, Copy, Paste, Cut, Undo, Redo, NewTab, CloseTab }
public enum Media { Louder, Quieter, Mute, PlayPause, Next, Previous }
public enum Scroll { Up, Down, Top, Bottom }

public readonly record struct Box(double X, double Y, double Width, double Height)
{
    public double Right => X + Width;
    public double Bottom => Y + Height;
}

public static class Places
{
    public static Box Frame(this Place place, Box area, Box now)
    {
        double w = area.Width / 2, h = area.Height / 2;
        Box At(double x, double y, double width, double height) => new(area.X + x, area.Y + y, width, height);
        Box Scaled(double scale, double cx, double cy)
        {
            double sw = Math.Min(area.Width, now.Width * scale), sh = Math.Min(area.Height, now.Height * scale);
            return new(Math.Min(Math.Max(cx - sw / 2, area.X), area.Right - sw), Math.Min(Math.Max(cy - sh / 2, area.Y), area.Bottom - sh), sw, sh);
        }
        return place switch
        {
            Place.Left => At(0, 0, w, area.Height), Place.Right => At(w, 0, w, area.Height),
            Place.Top => At(0, 0, area.Width, h), Place.Bottom => At(0, h, area.Width, h),
            Place.TopLeft => At(0, 0, w, h), Place.TopRight => At(w, 0, w, h),
            Place.BottomLeft => At(0, h, w, h), Place.BottomRight => At(w, h, w, h),
            Place.Full => area,
            Place.Centre => Scaled(1, area.X + w, area.Y + h),
            Place.Bigger => Scaled(1.25, now.X + now.Width / 2, now.Y + now.Height / 2),
            Place.Smaller => Scaled(0.8, now.X + now.Width / 2, now.Y + now.Height / 2),
            _ => now,
        };
    }
}

/// Something said to Yapyrus itself, such as "Papyrus, open Notepad".
public abstract record Command
{
    public sealed record Open(string App) : Command;
    public sealed record Search(string Query) : Command;
    public sealed record ShowNotes : Command;
    public sealed record ShowHome : Command;
    public sealed record Keys(Press Key) : Command;
    public sealed record Play(Media Key) : Command;
    public sealed record Rewrite(string How) : Command;
    public sealed record Move(Place Place, string? App) : Command;
    public sealed record Click(string Name) : Command;
    public sealed record Glide(Scroll Way) : Command;
    public sealed record Briefing(bool Home) : Command;
    public sealed record Ask(string Question) : Command;
    public sealed record Several(IReadOnlyList<Command> Steps) : Command
    {
        public bool Equals(Several? other) => other is not null && Steps.SequenceEqual(other.Steps);
        public override int GetHashCode() => Steps.Count;
    }

    public const string UsualName = "Papyrus";
    const RegexOptions Loose = RegexOptions.IgnoreCase | RegexOptions.CultureInvariant;
    static readonly char[] Edges = [' ', '.', '!', '?', ','];

    /// A command by itself, without the name first.
    public static Command? Known(string text) => Understand(text.Trim(Edges));

    /// What was said to it. "Papyrus" also matches the ways the model tends to spell it.
    public static string? Request(string text, string? called = null)
    {
        called ??= Settings.Current.CalledName;
        if (called != UsualName) return Wake.Rest(text, called) is { Length: > 0 } rest ? rest.Trim(Edges) : null;
        var start = Regex.Match(text, @"^(?:(?:hey|ok|okay)[,\s]+)?[yp]app?[iyaeu]a?r[uioe]s+[,.!:]?\s+", Loose);
        return start.Success ? text[start.Length..].Trim(Edges) : null;
    }

    /// Anything not recognised returns null and is typed as normal, so you can still write about papyrus.
    public static Command? Parse(string text, string? called = null)
    {
        if (Request(text, called) is not { } said) return null;
        return Understand(said) ?? (Regex.IsMatch(said, @"^(?:what|what's|who|who's|when|where|why|how|tell me|explain|ask)\b", Loose) ? new Ask(said) : null);
    }

    /// Once woken there's no need for the name, and anything unknown is a question.
    public static Command? HandsFree(string text)
    {
        var said = Request(text) ?? text.Trim(Edges);
        return said.Length == 0 ? null : Understand(said) ?? new Ask(said);
    }

    static Command? Understand(string said)
    {
        var request = Regex.Replace(said, @"^(?:please|can you|could you)\s+", "", Loose);
        if (Update(request) is { } update) return update;
        if (Single(request) is { } one) return one;
        // "Put Edge on the left and Notepad on the right": the second half borrows the first verb.
        var parts = Regex.Replace(request, @",?\s+(?:and then|then|and)\s+|,\s+", "\u0001", Loose).Split('\u0001', StringSplitOptions.RemoveEmptyEntries);
        if (parts.Length is < 2 or > 5) return null;
        var verb = request.Split(' ')[0];
        var steps = parts.Select(p => Single(p) ?? Single($"{verb} {p}")).ToList();
        return steps.Any(s => s is null) ? null : new Several(Joined(steps!));
    }

    static Command? Update(string request)
    {
        var said = request.ToLowerInvariant().Replace('’', '\'').Replace(",", "").Replace(".", "");
        const string phrases = @"wake up.*|.*dadd(?:y|y's|ies) home.*|good (?:morning|afternoon|evening)|(?:give me |what's )?(?:an |my |the |a )?(?:update|briefing|rundown|status|status update|status report)(?: on .*| for .*| of .*)?|brief me|(?:what's|what is|what has|what's been) (?:happening|going on|happened)(?: today)?|what happened today|what did i (?:do|miss)(?: today)?|how (?:was|is) my day.*|how's my day.*|catch me up";
        return Regex.IsMatch(said, $"^(?:{phrases})$") ? new Briefing(said.Contains("home")) : null;
    }

    /// In "open Edge and put it on the left", "it" is Edge.
    static List<Command> Joined(List<Command> steps)
    {
        string? last = null;
        return steps.Select(step =>
        {
            if (step is Open o) last = o.App;
            else if (step is Move { App: null } m) return m with { App = last };
            else if (step is Move n) last = n.App;
            return step;
        }).ToList();
    }

    static readonly Dictionary<string, Command> Fixed = new()
    {
        ["open my notes"] = new ShowNotes(), ["show my notes"] = new ShowNotes(),
        ["open dashboard"] = new ShowHome(), ["open the dashboard"] = new ShowHome(), ["show dashboard"] = new ShowHome(), ["show the dashboard"] = new ShowHome(),
        ["select all"] = new Keys(Press.SelectAll), ["select everything"] = new Keys(Press.SelectAll),
        ["copy"] = new Keys(Press.Copy), ["copy that"] = new Keys(Press.Copy), ["copy this"] = new Keys(Press.Copy),
        ["paste"] = new Keys(Press.Paste), ["paste that"] = new Keys(Press.Paste), ["cut"] = new Keys(Press.Cut), ["cut that"] = new Keys(Press.Cut),
        ["undo"] = new Keys(Press.Undo), ["undo that"] = new Keys(Press.Undo), ["redo"] = new Keys(Press.Redo), ["redo that"] = new Keys(Press.Redo),
        ["new tab"] = new Keys(Press.NewTab), ["open a new tab"] = new Keys(Press.NewTab), ["close tab"] = new Keys(Press.CloseTab), ["close this tab"] = new Keys(Press.CloseTab),
        ["volume up"] = new Play(Media.Louder), ["turn it up"] = new Play(Media.Louder), ["louder"] = new Play(Media.Louder),
        ["volume down"] = new Play(Media.Quieter), ["turn it down"] = new Play(Media.Quieter), ["quieter"] = new Play(Media.Quieter),
        ["mute"] = new Play(Media.Mute), ["unmute"] = new Play(Media.Mute),
        ["play"] = new Play(Media.PlayPause), ["pause"] = new Play(Media.PlayPause), ["play music"] = new Play(Media.PlayPause), ["pause music"] = new Play(Media.PlayPause),
        ["next"] = new Play(Media.Next), ["next song"] = new Play(Media.Next), ["next track"] = new Play(Media.Next), ["skip"] = new Play(Media.Next),
        ["previous song"] = new Play(Media.Previous), ["previous track"] = new Play(Media.Previous),
        ["scroll up"] = new Glide(Scroll.Up), ["scroll down"] = new Glide(Scroll.Down), ["page up"] = new Glide(Scroll.Up), ["page down"] = new Glide(Scroll.Down),
        ["scroll to the top"] = new Glide(Scroll.Top), ["go to the top"] = new Glide(Scroll.Top),
        ["scroll to the bottom"] = new Glide(Scroll.Bottom), ["go to the bottom"] = new Glide(Scroll.Bottom),
    };

    static Command? Single(string request)
    {
        if (Fixed.TryGetValue(request.ToLowerInvariant(), out var known)) return known;
        if (Window(request) is { } window) return window;
        string? After(string pattern)
        {
            var m = Regex.Match(request, $@"^(?:{pattern})\s+", Loose);
            return m.Success && m.Length < request.Length ? request[m.Length..] : null;
        }
        if (After("click on|click the|click|press the|press") is { } name) return new Click(Regex.Replace(name, @"\s+(?:button|link|tab)$", "", Loose));
        if (After("search for|search the web for|google|look up") is { } query) return new Search(query);
        // "Open Edge and Notepad" is two things, not an app with a long name.
        if (After("open|launch|switch to|start|run") is { } app) return Regex.IsMatch(app, @"\s(?:and|then)\s", Loose) ? null : new Open(app);
        if (After("make|rewrite|reword|shorten|translate|fix|correct|summari[sz]e|simplify|turn|expand|polish|format|tidy") is not null) return new Rewrite(request);
        return null;
    }

    static readonly (string Words, Place Place)[] Spots =
    [
        (@"top[\s-]+left", Place.TopLeft), (@"top[\s-]+right", Place.TopRight), (@"bottom[\s-]+left", Place.BottomLeft), (@"bottom[\s-]+right", Place.BottomRight),
        ("left", Place.Left), ("right", Place.Right), ("top", Place.Top), ("bottom", Place.Bottom), ("middle|centre|center", Place.Centre),
        (@"(?:other|next|second)\s+(?:screen|display|monitor)", Place.NextScreen),
    ];

    /// "Move Edge to the left", "put this on my other screen", "make this window bigger".
    static Command? Window(string request)
    {
        if (Regex.IsMatch(request, @"\s(?:and|then)\s|,", Loose)) return null; // more than one thing is split up first
        Match Try(string pattern) => Regex.Match(request, $"^{pattern}$", Loose);
        static string? App(string name)
        {
            name = Regex.Replace(name, @"^(?:the|my)\s+|\s+window$", "", Loose);
            return new[] { "", "it", "this", "that", "window", "this window", "the window" }.Contains(name.ToLowerInvariant()) ? null : name;
        }
        foreach (var (words, place) in Spots)
        {
            var m = Try($@"(?:put|move|send|snap|drag)\s+(.+?)\s+(?:(?:on|to|in|into|onto|at)\s+)?(?:the\s+|my\s+)?(?:{words})(?:\s+(?:side|half|corner))?(?:\s+of\s+(?:the|my)\s+screen)?");
            if (m.Success) return new Move(place, App(m.Groups[1].Value));
        }
        var size = Try(@"make\s+(this|it|that|this window|the window|.+? window)\s+(bigger|larger|smaller|full screen|fullscreen|fill the screen)");
        if (size.Success)
        {
            var place = size.Groups[2].Value.ToLowerInvariant() switch { "bigger" or "larger" => Place.Bigger, "smaller" => Place.Smaller, _ => Place.Full };
            return new Move(place, App(size.Groups[1].Value));
        }
        foreach (var (words, place) in new[] { (@"(?:maximi[sz]e|full\s?screen)", Place.Full), ("minimi[sz]e", Place.Away), ("cent(?:re|er)", Place.Centre) })
        {
            var m = Try($@"{words}(?:\s+(.+))?");
            if (m.Success) return new Move(place, App(m.Groups[1].Value));
        }
        return null;
    }
}

public static class AppFinder
{
    static string Plain(string s) => new(s.ToLowerInvariant().Where(char.IsLetterOrDigit).ToArray());

    /// Exact name first, then a name that starts with or contains what was said.
    public static string? Best(string said, IEnumerable<string> names)
    {
        var want = Plain(Regex.Replace(said, @"^(?:the|my)\s+|\s+app$", "", RegexOptions.IgnoreCase));
        if (want.Length == 0) return null;
        var all = names.OrderBy(n => n.Length).ToList();
        if (all.FirstOrDefault(n => Plain(n) == want) is { } exact) return exact;
        if (want.Length < 3) return null;
        return all.FirstOrDefault(n => Plain(n).StartsWith(want)) ?? all.FirstOrDefault(n => n.Split(' ').Any(p => Plain(p) == want))
            ?? all.FirstOrDefault(n => Plain(n).Length >= 4 && want.StartsWith(Plain(n)));
    }
}
