using System.Collections.ObjectModel;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Yapyrus;

/// Everything Yapyrus saves is in one folder in your own user account.
public static class Store
{
    public static string Folder { get; set; } =
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Yapyrus");
    public static string At(string name) => Path.Combine(Folder, name);

    /// Written beside the old file, then swapped in, so a crash can't leave half a file.
    public static void Save<T>(string file, T value)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(file)!);
        var fresh = file + ".new";
        File.WriteAllText(fresh, JsonSerializer.Serialize(value));
        File.Move(fresh, file, overwrite: true);
    }

    public static T? Load<T>(string file) where T : class
    {
        if (!File.Exists(file)) return null;
        try { return JsonSerializer.Deserialize<T>(File.ReadAllText(file)); }
        catch (JsonException)
        {
            // Unreadable, so set it aside instead of writing over it.
            try { File.Move(file, $"{file}.damaged-{DateTimeOffset.Now.ToUnixTimeSeconds()}"); } catch (IOException) { }
            return null;
        }
    }
}

public enum DoubleTap { Note, Assistant, Nothing }
public enum Look { Pill, Bottom, Cursor, Orb, Edge }
public enum TalkKey { RightCtrl, RightAlt, RightShift, LeftAlt }

public sealed class Settings
{
    public bool Welcomed { get; set; }
    public TalkKey Key { get; set; } = TalkKey.RightCtrl;
    public DoubleTap Twice { get; set; } = DoubleTap.Note;
    public Look Look { get; set; } = Look.Pill;
    public bool TidyUp { get; set; } = true;
    public bool Commands { get; set; } = true;
    public string Name { get; set; } = "";
    public bool WakeWords { get; set; }
    public string WakePhrase { get; set; } = "";
    public bool Claps { get; set; }
    public string Model { get; set; } = "LmStudio";

    public string CalledName => Name.Any(char.IsLetter) ? Name : Command.UsualName;
    public string Phrase => WakePhrase.Any(char.IsLetter) ? WakePhrase : "Wake up";

    static string File => Store.At("settings.json");
    public static Settings Current { get; private set; } = new();
    public static void Read() => Current = Store.Load<Settings>(File) ?? new();
    public void Save() => Store.Save(File, this);
}

public sealed record Note(Guid Id, DateTime Date, string Text);

/// Notes stay until you delete them.
public sealed class Notes
{
    readonly string file;
    public List<Note> All { get; private set; }
    public Note? LastDeleted { get; private set; }
    public event Action? Changed;

    public Notes(string? file = null)
    {
        this.file = file ?? Store.At("notes.json");
        All = Store.Load<List<Note>>(this.file) ?? [];
    }

    public void Add(string text) { All.Insert(0, new(Guid.NewGuid(), DateTime.Now, text)); Save(); Changed?.Invoke(); }

    /// Doesn't raise Changed, because the text box already shows it.
    public void Edit(Guid id, string text)
    {
        var i = All.FindIndex(n => n.Id == id);
        if (i < 0 || All[i].Text == text) return;
        All[i] = All[i] with { Text = text };
        Save();
    }

    public void Delete(Guid id)
    {
        LastDeleted = All.FirstOrDefault(n => n.Id == id);
        All.RemoveAll(n => n.Id == id);
        Save(); Changed?.Invoke();
    }

    public void UndoDelete()
    {
        if (LastDeleted is not { } note) return;
        LastDeleted = null;
        var i = All.FindIndex(n => n.Date < note.Date);
        All.Insert(i < 0 ? All.Count : i, note);
        Save(); Changed?.Invoke();
    }

    public void ForgetDeleted() { LastDeleted = null; Changed?.Invoke(); }

    /// A Markdown list, ready for Obsidian, Notion or a text file.
    public string Markdown => string.Join('\n', All.Select(n => $"- {n.Date:yyyy-MM-dd}: {n.Text.Replace("\n", "\n  ")}"));

    void Save() => Store.Save(file, All);
}

/// The words from recent dictations. Only ever in memory, and gone after 20 minutes or when Yapyrus closes.
public sealed class History
{
    public sealed record Entry(DateTime Date, string Text, string? App);
    public static readonly TimeSpan Lifetime = TimeSpan.FromMinutes(20);
    public List<Entry> Entries { get; } = [];
    public event Action? Changed;

    public void Add(string text, string? app, DateTime? at = null) { Entries.Insert(0, new(at ?? DateTime.Now, text, app)); Changed?.Invoke(); }
    public void Clear() { Entries.Clear(); Changed?.Invoke(); }
    public void DeleteExpired(DateTime? now = null)
    {
        if (Entries.RemoveAll(e => (now ?? DateTime.Now) - e.Date >= Lifetime) > 0) Changed?.Invoke();
    }
}

/// Things you say, and what Yapyrus should type or do instead.
public sealed class Words
{
    public sealed record Entry(string Say, string Type, bool IsCommand = false);
    readonly string file;
    public List<Entry> Entries { get; private set; }
    public event Action? Changed;

    public Words(string? file = null)
    {
        this.file = file ?? Store.At("words.json");
        Entries = Store.Load<List<Entry>>(this.file) ?? [];
    }

    /// Adding a phrase that's already there replaces it.
    public void Add(string say, string type, bool isCommand = false)
    {
        say = say.Trim();
        if (!say.Any(char.IsLetterOrDigit) || type.Length == 0) return;
        Entries.RemoveAll(e => string.Equals(e.Say, say, StringComparison.OrdinalIgnoreCase));
        Entries.Insert(0, new(say, type, isCommand));
        Store.Save(file, Entries); Changed?.Invoke();
    }

    public void Remove(Entry entry) { Entries.Remove(entry); Store.Save(file, Entries); Changed?.Invoke(); }

    public string Apply(string text) => Apply(Entries.Where(e => !e.IsCommand), text);

    /// The command you've given this phrase, if it's all that was said.
    public Command? CommandFor(string text)
    {
        var said = Phrase.Parts(text);
        if (said.Length == 0) return null;
        return Entries.FirstOrDefault(e => e.IsCommand && Phrase.Parts(e.Say).SequenceEqual(said)) is { } found ? Command.Known(found.Type) : null;
    }

    public static string Apply(IEnumerable<Entry> entries, string text)
    {
        var known = entries.Select(e => (Parts: Phrase.Parts(e.Say), e.Type)).Where(e => e.Parts.Length > 0)
            .OrderByDescending(e => e.Parts.Length).ToList();
        if (known.Count == 0) return text;
        // Said by itself, a phrase becomes exactly what was saved, without the full stop speech adds.
        var all = Phrase.Parts(text);
        foreach (var k in known) if (k.Parts.SequenceEqual(all)) return k.Type;
        var pattern = string.Join('|', known.Select(k => "(" + string.Join(@"[\s,.-]+", k.Parts.Select(Regex.Escape)) + ")"));
        // One pass, so what is typed is never replaced again.
        return Regex.Replace(text, $@"(?<![\p{{L}}\p{{N}}])(?:{pattern})(?![\p{{L}}\p{{N}}])", m =>
        {
            for (var i = 0; i < known.Count; i++) if (m.Groups[i + 1].Success) return known[i].Type;
            return m.Value;
        }, RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    }
}

/// One line per dictation. Counts only: the words themselves are not saved.
public sealed record DictationRecord(DateTime Date, int Words, double Seconds, string? App);

public static class StatsLog
{
    static string Usual => Store.At("dictations.jsonl");

    public static void Add(DictationRecord record, string? file = null)
    {
        file ??= Usual;
        Directory.CreateDirectory(Path.GetDirectoryName(file)!);
        File.AppendAllText(file, JsonSerializer.Serialize(record) + "\n");
    }

    public static List<DictationRecord> Read(string? file = null)
    {
        file ??= Usual;
        var found = new List<DictationRecord>();
        if (!File.Exists(file)) return found;
        foreach (var line in File.ReadLines(file))
        {
            try { if (JsonSerializer.Deserialize<DictationRecord>(line) is { } r) found.Add(r); } catch (JsonException) { }
        }
        return found;
    }
}

public sealed class Summary
{
    public sealed record Day(DateTime Date, int Words);
    public sealed record AppShare(string App, int Words, double Share);
    const double TypingSpeed = 40; // words a minute, a common average

    public int Words, ThisWeek, WordsPerMinute, Streak;
    public double SecondsSaved;
    public List<Day> LastDays = [];
    public List<AppShare> TopApps = [];
    public string? TopAppToday;
    public int Today => LastDays.Count > 0 ? LastDays[^1].Words : 0;

    public Summary() : this([], DateTime.Today) { }

    public Summary(IReadOnlyCollection<DictationRecord> records, DateTime today)
    {
        today = today.Date;
        Words = records.Sum(r => r.Words);
        var seconds = records.Sum(r => r.Seconds);
        if (seconds > 0) WordsPerMinute = (int)Math.Round(Words / (seconds / 60), MidpointRounding.AwayFromZero);
        SecondsSaved = Math.Max(0, Words / TypingSpeed * 60 - seconds);
        var days = records.GroupBy(r => r.Date.Date).ToDictionary(g => g.Key, g => g.Sum(r => r.Words));
        int On(int ago) => days.GetValueOrDefault(today.AddDays(-ago));
        LastDays = Enumerable.Range(0, 30).Reverse().Select(ago => new Day(today.AddDays(-ago), On(ago))).ToList();
        ThisWeek = LastDays.TakeLast(7).Sum(d => d.Words);
        // Today only counts against the streak once it is over.
        for (var ago = On(0) > 0 ? 0 : 1; On(ago) > 0; ago++) Streak++;
        static List<IGrouping<string, DictationRecord>> ByApp(IEnumerable<DictationRecord> r) =>
            r.Where(x => x.App != null).GroupBy(x => x.App!).OrderByDescending(g => g.Sum(x => x.Words)).ThenBy(g => g.Key).ToList();
        var total = Math.Max(1, records.Where(r => r.App != null).Sum(r => r.Words));
        TopApps = ByApp(records).Take(5).Select(g => new AppShare(g.Key, g.Sum(r => r.Words), (double)g.Sum(r => r.Words) / total)).ToList();
        TopAppToday = ByApp(records.Where(r => r.Date.Date == today)).FirstOrDefault()?.Key;
    }
}
