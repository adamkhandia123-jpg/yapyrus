using Xunit;

namespace Yapyrus.Tests;

public class TextTests
{
    [Theory]
    [InlineData("Um, let's meet at 2, actually 3.", "Let's meet at 3.")]
    [InlineData("I, uh, think we should go", "I think we should go")]
    [InlineData("So um yeah make it blue", "So yeah make it blue")]
    [InlineData("I want to I want to go home", "I want to go home")]
    [InlineData("Can can you check the the chart?", "Can you check the chart?")]
    [InlineData("See you on Monday, no, Tuesday.", "See you on Tuesday.")]
    [InlineData("Move it to the top. Um, then stop.", "Move it to the top. Then stop.")]
    [InlineData("That's it, um.", "That's it.")]
    [InlineData("Uh", "")]
    public void Tidies(string heard, string tidy) => Assert.Equal(tidy, TidyUp.Clean(heard));

    [Theory]
    [InlineData("I actually like it.")] [InlineData("It was very very good.")] [InlineData("She said that that was fine.")]
    [InlineData("No no no, stop.")] [InlineData("Call 020 020 1234.")] [InlineData("The number is 5 5 5.")]
    [InlineData("Bring an umbrella to the museum.")] [InlineData("I have two dogs. Two cats too.")] [InlineData("Is it 3 or 4?")]
    [InlineData("Yes. Yes, do it.")] [InlineData("Version 1.2.3 is out.")] [InlineData("There's no two ways about it.")]
    [InlineData("Go to example.com now.")] [InlineData("He had had enough.")] [InlineData("May I come in?")]
    public void LeavesAlone(string text) => Assert.Equal(text, TidyUp.Clean(text));

    [Fact]
    public void HoldsBackAnUnconfirmedWord()
    {
        Assert.Equal("the dashboard to", LiveText.Steady("the dashboard to fine", "the dashboard to"));
        Assert.Equal("the dashboard to feel.", LiveText.Steady("the dashboard to feel.", "the dashboard to feel"));
        Assert.Equal("", LiveText.Steady("Yes", ""));
        Assert.Equal("", LiveText.Steady("", "a"));
    }

    [Theory]
    [InlineData("jarvis", "javis", true)] [InlineData("jarvis", "travis", false)] [InlineData("wake", "make", false)] [InlineData("a", "a", true)]
    public void ForgivesOneLetter(string a, string b, bool same) => Assert.Equal(same, Phrase.Alike(a, b));
}

public class WordsTests
{
    static readonly Words.Entry[] Entries = [new("my address", "12 Example Street, London"), new("my", "MY"), new("jon smith", "John Smyth"), new("C++", "C++"), new("costs", @"$1 \ each")];

    [Theory]
    [InlineData("My address.", "12 Example Street, London")]
    [InlineData("Send it to my address, please.", "Send it to 12 Example Street, London, please.")]
    [InlineData("Ask Jon Smith about my dog.", "Ask John Smyth about MY dog.")]
    [InlineData("Ask Jon, Smith.", "Ask John Smyth.")]
    [InlineData("The mystery of army life.", "The mystery of army life.")]
    [InlineData("It costs a lot.", @"It $1 \ each a lot.")]
    public void Replaces(string heard, string typed) => Assert.Equal(typed, Words.Apply(Entries, heard));

    [Fact]
    public void SavesReplacesAndRunsCommands()
    {
        var file = Path.Combine(Path.GetTempPath(), $"{Guid.NewGuid()}.json");
        var words = new Words(file);
        words.Add(" Email ", "a@example.com");
        words.Add("email", "b@example.com");
        words.Add("...", "ignored");
        words.Add("movie time", "open Netflix and make it full screen", isCommand: true);
        Assert.Equal(["movie time", "email"], new Words(file).Entries.Select(e => e.Say));
        Assert.Equal(new Command.Several([new Command.Open("Netflix"), new Command.Move(Place.Full, "Netflix")]), words.CommandFor("Movie time."));
        Assert.Null(words.CommandFor("email"));
    }
}

public class CommandTests
{
    public static TheoryData<string, Command> Known => new()
    {
        { "Papyrus, open safari.", new Command.Open("safari") }, { "Hey papyrus, search for train times.", new Command.Search("train times") },
        { "Papyrus, open my notes.", new Command.ShowNotes() }, { "Papyrus, make this shorter.", new Command.Rewrite("make this shorter") },
        { "Papyrus, please translate this to French.", new Command.Rewrite("translate this to French") },
        { "Papyrus, undo that.", new Command.Keys(Press.Undo) }, { "Papyrus, volume down.", new Command.Play(Media.Quieter) },
        { "Papyrus, put Edge on the left.", new Command.Move(Place.Left, "Edge") }, { "Papyrus, move this to my other screen.", new Command.Move(Place.NextScreen, null) },
        { "Papyrus, make this window bigger.", new Command.Move(Place.Bigger, null) }, { "Papyrus, snap Notepad to the top right corner.", new Command.Move(Place.TopRight, "Notepad") },
        { "Papyrus, maximize.", new Command.Move(Place.Full, null) }, { "Papyrus, minimise the Notepad window.", new Command.Move(Place.Away, "Notepad") },
        { "Papyrus, click Send.", new Command.Click("Send") }, { "Papyrus, press the Save button.", new Command.Click("Save") }, { "Papyrus, scroll down.", new Command.Glide(Scroll.Down) },
        { "Papyrus, open Edge and Notepad.", new Command.Several([new Command.Open("Edge"), new Command.Open("Notepad")]) },
        { "Papyrus, put Edge on the left and Notepad on the right.", new Command.Several([new Command.Move(Place.Left, "Edge"), new Command.Move(Place.Right, "Notepad")]) },
        { "Papyrus, open Edge and then put it on the left.", new Command.Several([new Command.Open("Edge"), new Command.Move(Place.Left, "Edge")]) },
        { "Papyrus, make this shorter and friendlier.", new Command.Rewrite("make this shorter and friendlier") },
        { "Papyrus, what's happening today?", new Command.Briefing(false) }, { "Papyrus, why is the sky blue?", new Command.Ask("why is the sky blue") },
        { "Yapirus, open Edge", new Command.Open("Edge") }, { "Papyarus open Edge.", new Command.Open("Edge") },
    };

    [Theory, MemberData(nameof(Known))]
    public void Understands(string said, Command command) => Assert.Equal(command, Command.Parse(said, "Papyrus"));

    [Theory]
    [InlineData("Papyrus is an old kind of paper.")] [InlineData("Open Safari.")] [InlineData("I read about papyrus, open the book.")]
    [InlineData("Papyrus.")] [InlineData("Papyrus, that's a nice word.")] [InlineData("Make this shorter.")] [InlineData("Papers, open the drawer.")]
    public void TypesEverythingElse(string said) => Assert.Null(Command.Parse(said, "Papyrus"));

    [Fact]
    public void AnswersToAnotherName()
    {
        Assert.Equal(new Command.Open("Edge"), Command.Parse("Javis, open Edge.", "Jarvis"));
        Assert.Null(Command.Parse("Papyrus, open Edge.", "Jarvis"));
        Assert.Equal(new Command.Briefing(true), Command.HandsFree("Daddy's home."));
    }

    [Fact]
    public void FindsApps()
    {
        string[] names = ["Microsoft Edge", "Notepad", "Notion", "Google Chrome", "Word", "WordPad", "Photos"];
        Assert.Equal("Google Chrome", AppFinder.Best("chrome", names));
        Assert.Equal("Microsoft Edge", AppFinder.Best("edge", names));
        Assert.Equal("Word", AppFinder.Best("word", names));
        Assert.Equal("Notepad", AppFinder.Best("the notepad app", names));
        Assert.Null(AppFinder.Best("spreadsheet", names));
    }

    [Fact]
    public void WindowsStayOnTheScreen()
    {
        Box area = new(100, 0, 1000, 800), now = new(900, 700, 600, 500);
        foreach (var place in Enum.GetValues<Place>().Except([Place.NextScreen, Place.Away]))
        {
            var f = place.Frame(area, now);
            Assert.True(f.X >= area.X && f.Y >= area.Y && f.Right <= area.Right + 0.01 && f.Bottom <= area.Bottom + 0.01, $"{place} {f}");
        }
        Assert.Equal(new Box(600, 0, 500, 800), Place.Right.Frame(area, now));
    }
}

public class KeyTests
{
    readonly KeyGesture g = new();
    KeyAction Tap(double at, Mode mode, double hold = 0.05)
    {
        g.Handle(1, true, true, false, false, at, mode);
        return g.Handle(1, false, true, false, false, at + hold, mode).Action;
    }

    [Fact] public void TapTogglesAndHoldDoesNothing() { Assert.Equal(KeyAction.Toggle, Tap(0, Mode.Idle)); Assert.Equal(KeyAction.None, Tap(5, Mode.Idle, 1)); }

    [Fact]
    public void ShortcutsAreNotTaps()
    {
        g.Handle(1, true, true, false, false, 0, Mode.Idle);
        g.Handle('C', true, false, false, false, 0.1, Mode.Idle);
        g.Handle('C', false, false, false, false, 0.15, Mode.Idle);
        g.Handle(1, true, true, false, false, 0.16, Mode.Idle); // held keys repeat
        Assert.Equal(KeyAction.None, g.Handle(1, false, true, false, false, 0.2, Mode.Idle).Action);
        g.Handle(1, true, true, false, false, 1, Mode.Idle);
        Assert.Equal(KeyAction.None, g.Handle(1, false, true, false, clicked: true, 1.1, Mode.Idle).Action);
        Assert.Equal(KeyAction.Toggle, Tap(3, Mode.Idle));
    }

    [Fact]
    public void QuickSecondTapIsDifferent()
    {
        Assert.Equal(KeyAction.Toggle, Tap(0, Mode.Idle));
        Assert.Equal(KeyAction.Second, Tap(0.2, Mode.Listening));
        Assert.Equal(KeyAction.Toggle, Tap(0.4, Mode.Listening));
        Assert.Equal(KeyAction.Toggle, Tap(3, Mode.Listening));
    }

    [Fact]
    public void EnterSendsOnceAndIsHidden()
    {
        Assert.Equal((KeyAction.None, false), g.Handle(KeyGesture.Enter, true, false, false, false, 0, Mode.Idle));
        g.Handle(KeyGesture.Enter, false, false, false, false, 0, Mode.Idle);
        Assert.Equal((KeyAction.None, false), g.Handle(KeyGesture.Enter, true, false, modifiers: true, false, 0, Mode.Listening));
        Assert.Equal((KeyAction.Send, true), g.Handle(KeyGesture.Enter, true, false, false, false, 0, Mode.Listening));
        Assert.Equal((KeyAction.None, true), g.Handle(KeyGesture.Enter, true, false, false, false, 0.3, Mode.Transcribing));
        Assert.True(g.Handle(KeyGesture.Enter, false, false, false, false, 0.4, Mode.Idle).Swallow);
        Assert.Equal((KeyAction.Cancel, true), g.Handle(KeyGesture.Escape, true, false, false, false, 1, Mode.Listening));
    }
}

public class SavingTests
{
    static string Fresh => Path.Combine(Path.GetTempPath(), Guid.NewGuid().ToString(), "f.json");

    [Fact]
    public void NotesSaveEditAndUndo()
    {
        var file = Fresh;
        var notes = new Notes(file);
        foreach (var t in new[] { "a", "b", "c" }) notes.Add(t);
        notes.Edit(notes.All[2].Id, "a, changed");
        notes.Delete(notes.All[1].Id);
        Assert.Equal(["c", "a, changed"], new Notes(file).All.Select(n => n.Text));
        notes.UndoDelete();
        Assert.Equal(["c", "b", "a, changed"], new Notes(file).All.Select(n => n.Text));
    }

    [Fact]
    public void DamagedFilesAreKept()
    {
        var file = Fresh;
        Directory.CreateDirectory(Path.GetDirectoryName(file)!);
        File.WriteAllText(file, "not json");
        Assert.Empty(new Notes(file).All);
        Assert.Contains(Directory.GetFiles(Path.GetDirectoryName(file)!), f => f.Contains("damaged"));
    }

    [Fact]
    public void HistoryForgetsAfterTwentyMinutes()
    {
        var history = new History();
        var start = DateTime.Now;
        history.Add("old", null, start);
        history.Add("new", null, start.AddMinutes(10));
        history.DeleteExpired(start.AddMinutes(20));
        Assert.Equal("new", Assert.Single(history.Entries).Text);
    }

    [Fact]
    public void SummaryAddsUp()
    {
        var today = new DateTime(2026, 12, 28);
        var s = new Summary([new(today.AddDays(-8), 100, 60, "a"), new(today.AddDays(-2), 200, 60, "b"), new(today.AddDays(-1), 40, 30, "a"), new(today.AddDays(-1), 60, 30, "b")], today);
        Assert.Equal((400, 133, 420.0, 2, 300), (s.Words, s.WordsPerMinute, s.SecondsSaved, s.Streak, s.ThisWeek));
        Assert.Equal(["b", "a"], s.TopApps.Select(a => a.App));
        Assert.Equal(30, s.LastDays.Count);
        Assert.Equal(0, new Summary().Streak);
    }

    [Fact]
    public void LogRoundTrips()
    {
        var file = Fresh;
        StatsLog.Add(new(DateTime.Now, 3, 1.5, "x"), file);
        File.AppendAllText(file, "broken\n");
        StatsLog.Add(new(DateTime.Now, 4, 1, null), file);
        Assert.Equal([3, 4], StatsLog.Read(file).Select(r => r.Words));
        Assert.Equal(4, Phrase.WordCount("Hello there, it's me."));
    }

    [Fact]
    public void BriefingSoundsRight()
    {
        var t = new Today(new DateTime(2026, 12, 28, 9, 5, 0), 1200, "Edge", 3, 1, 20);
        var said = t.Briefing(home: true);
        Assert.StartsWith("Welcome home. It's ", said);
        Assert.Contains("Monday 28 December. You've spoken 1,200 words today, mostly in Edge. That's 3 days in a row. You saved 1 note. Your battery is at 20 percent", said);
        Assert.Equal("Your battery is at 20 percent.", t.Answer("How's my battery?"));
        Assert.Null(t.Answer("Why is the sky blue?"));
    }

    [Fact] public void DropsThinking() => Assert.Equal("Hi Sam.", LocalAI.Tidy("<think>Hmm,\nshorter.</think>\n<text>\nHi Sam.\n</text>"));
}

public class SoundTests
{
    static float[] Tone(double hz, double seconds, int rate = 16_000, double loud = 0.3) =>
        Enumerable.Range(0, (int)(seconds * rate)).Select(i => (float)(Math.Sin(i * hz * 2 * Math.PI / rate) * loud)).ToArray();

    [Theory]
    [InlineData(48_000)] [InlineData(44_100)] [InlineData(16_000)] [InlineData(96_000)]
    public void ResamplingKeepsSpeechAndDropsWhatCantFit(int rate)
    {
        static double Level(float[] s) => Math.Sqrt(s.Skip(800).Average(x => (double)x * x));
        float[] Run(double hz)
        {
            var r = new Resampler(rate, 2);
            var stereo = Tone(hz, 1, rate).SelectMany(x => new[] { x, x }).ToArray();
            var made = new List<float>();
            for (var i = 0; i < stereo.Length; i += 960) made.AddRange(r.Convert(stereo.AsSpan(i, Math.Min(960, stereo.Length - i))));
            return made.ToArray();
        }
        var kept = Run(1000);
        Assert.InRange(kept.Length, 15_900, 16_100);
        Assert.InRange(Level(kept), 0.2, 0.225);
        if (rate > 32_000) Assert.True(Level(Run(12_000)) < 0.01);
    }

    [Fact]
    public async Task LongRecordingsAreCutInPauses()
    {
        var sound = Tone(200, 14).Concat(new float[16_000]).Concat(Tone(200, 5)).ToArray();
        var cut = RollingText.Cut(sound, 0);
        Assert.InRange(cut!.Value, 14 * 16_000, 15 * 16_000);
        Assert.Null(RollingText.Cut(Tone(200, 10), 0));
        Assert.NotNull(RollingText.Cut(Tone(200, 40), 0)); // no pause at all still gets divided
        var sizes = new List<int>();
        var rolling = new RollingText(s => { sizes.Add(s.Length); return Task.FromResult($"{sizes.Count}"); });
        await rolling.Read(sound);
        Assert.Equal("1 3", await rolling.Read(sound, last: true));
        Assert.Equal(3, sizes.Count); // the finished part wasn't read twice
    }

    [Fact]
    public void HearsTwoClapsOnly()
    {
        var random = new Random(4);
        float[] Clap() => Enumerable.Range(0, 800).Select(i => (float)((random.NextDouble() * 2 - 1) * 0.8 * Math.Exp(-i / 110.0))).ToArray();
        float[] Room(double s) => Enumerable.Range(0, (int)(s * 16_000)).Select(_ => (float)((random.NextDouble() - 0.5) * 0.004)).ToArray();
        bool Heard(int claps, double gap = 0.35)
        {
            var d = new ClapDetector();
            var sound = Room(1).ToList();
            for (var i = 0; i < claps; i++) { sound.AddRange(Clap()); sound.AddRange(Room(gap - 0.05)); }
            sound.AddRange(Room(1));
            return d.Hear(sound.ToArray());
        }
        Assert.True(Heard(2));
        Assert.False(Heard(1));
        Assert.False(Heard(3));
        Assert.False(Heard(8, 0.2));
    }

    [Fact]
    public void WakesOnlyWhenCalledFirst()
    {
        Assert.Equal("what time is it", Wake.Rest("Wake up, what time is it?", "Wake up"));
        Assert.Equal("", Wake.Rest("Hey, wake up!", "Wake up"));
        Assert.Null(Wake.Rest("I didn't wake up.", "Wake up"));
        var cutter = new SpeechCutter();
        Assert.NotNull(cutter.Hear(new float[16_000].Concat(Tone(300, 1)).Concat(new float[16_000]).ToArray()));
        Assert.Null(new SpeechCutter().Hear(Tone(300, 12).Concat(new float[16_000]).ToArray()));
    }

    /// Needs the speech model, so it only runs where YAPYRUS_SPEECH says where that is.
    [Fact]
    public async Task HearsRealSpeech()
    {
        if (Environment.GetEnvironmentVariable("YAPYRUS_SPEECH") is not { } folder || Environment.GetEnvironmentVariable("YAPYRUS_SAMPLE") is not { } wav) return;
        var bytes = File.ReadAllBytes(wav);
        var at = bytes.AsSpan().IndexOf("data"u8) + 8;
        var sound = Enumerable.Range(0, (bytes.Length - at) / 2).Select(i => BitConverter.ToInt16(bytes, at + i * 2) / 32768f).ToArray();
        using var t = new Transcriber(folder);
        await t.Prepare();
        var clock = System.Diagnostics.Stopwatch.StartNew();
        var text = await new RollingText(t.Transcribe).Read(sound, last: true);
        Console.WriteLine($"{sound.Length / 16_000.0:0.0}s of speech in {clock.Elapsed.TotalSeconds:0.00}s: {text}");
        Assert.True(Phrase.WordCount(text) > 4);
    }
}
