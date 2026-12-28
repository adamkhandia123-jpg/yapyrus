using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Platform.Storage;
using Avalonia.Threading;

namespace Yapyrus.Ui;

/// Write or say one at the top, and the rest fill the page like cards on a board.
sealed class NotesPage : PageView
{
    readonly TextBox draft = Make.Box("New note", "Write something down", size: 18), search = Make.Box("Search notes", "Search");
    readonly Panel board = new();
    readonly DispatcherTimer undo = new() { Interval = TimeSpan.FromSeconds(8) };

    public NotesPage(Brain brain) : base(brain)
    {
        draft.AcceptsReturn = false;
        draft.TextWrapping = TextWrapping.Wrap;
        draft.Background = Brushes.Transparent;
        draft.Padding = new(0, 4);
        draft.KeyDown += (_, e) => { if (e.Key == Key.Enter) { Add(); e.Handled = true; } };
        search.Width = 170;
        search.CornerRadius = new(15);
        search.Padding = new(13, 6);
        search.PropertyChanged += (_, e) => { if (e.Property == TextBox.TextProperty) Fill(); };
        undo.Tick += (_, _) => { undo.Stop(); brain.Notes.ForgetDeleted(); };
        brain.Notes.Changed += Fill;
    }

    /// Dealt out in turn, so the newest are always along the top.
    public static List<Note>[] Deal(IReadOnlyList<Note> notes, int columns) =>
        Enumerable.Range(0, Math.Max(1, columns)).Select(c => notes.Where((_, i) => i % Math.Max(1, columns) == c).ToList()).ToArray();

    void Add()
    {
        var text = draft.Text?.Trim() ?? "";
        if (text.Length == 0) return;
        draft.Text = "";
        search.Text = "";
        Brain.Notes.Add(text);
        draft.Focus();
    }

    protected override Control Build()
    {
        foreach (Control c in new Control[] { draft, search, board }) (c.Parent as Panel)?.Children.Remove(c);
        Pill copy = null!;
        copy = Make.Button("Copy all", async () => { await Paster.Copy(Brain.Notes.Markdown); copy.Label = "Copied"; await Task.Delay(1500); copy.Label = "Copy all"; });
        var right = Make.Row(8, search, copy);
        right.HorizontalAlignment = HorizontalAlignment.Right;
        var composer = Make.Tile("New note", Make.Column(12, draft, new Panel { Children = { Make.Row(8, Make.Button("Save", Add, strong: true), Make.Button("Say it", Brain.Dictation.Note)), right } }));
        Fill();
        return Make.Column(12, Make.Title("Notes", $"Tap {SettingsPage.NameOf(Settings.Current.Key)} twice in any app to say one, or write it here. They’re saved on this PC until you delete them."), composer, board);
    }

    void Fill()
    {
        var wanted = search.Text?.Trim() ?? "";
        var shown = Brain.Notes.All.Where(n => wanted.Length == 0 || n.Text.Contains(wanted, StringComparison.CurrentCultureIgnoreCase)).ToList();
        var parts = Make.Column(12);
        if (Brain.Notes.LastDeleted is not null)
        {
            undo.Stop(); undo.Start();
            var words = Make.Medium("Note deleted", 13);
            words.VerticalAlignment = VerticalAlignment.Center;
            parts.Children.Add(new Border { Background = Paint.Red, CornerRadius = new(24), Padding = new(18, 9), Child = Make.Columns("*,Auto", 10, words, Make.Button("Undo", Brain.Notes.UndoDelete)) });
        }
        if (shown.Count == 0)
        {
            var title = Make.Text(Brain.Notes.All.Count == 0 ? "No notes yet" : "Nothing matches", 22, null, FontWeight.Light);
            var detail = Make.Caption(Brain.Notes.All.Count == 0 ? "Your first one will land here." : "Try a different word.");
            title.HorizontalAlignment = detail.HorizontalAlignment = HorizontalAlignment.Center;
            var middle = Make.Column(8, title, detail);
            middle.VerticalAlignment = VerticalAlignment.Center;
            parts.Children.Add(new Border { Background = Paint.White(0.04), CornerRadius = new(26), MinHeight = Math.Max(220, Room.Height - 440), Child = middle });
        }
        else
        {
            var columns = Deal(shown, Math.Max(2, (int)(Room.Width / 380)));
            parts.Children.Add(Make.Columns(string.Join(',', columns.Select(_ => "*")), 12, columns.Select(c => (Control)Make.Column(12, c.Select(Card).ToArray())).ToArray()));
        }
        board.Place(parts);
    }

    Control Card(Note note)
    {
        var text = Make.Box("Note", "Empty note", note.Text, 16);
        text.Background = Brushes.Transparent;
        text.Padding = new(0);
        text.TextWrapping = TextWrapping.Wrap;
        text.AcceptsReturn = true;
        text.PropertyChanged += (_, e) => { if (e.Property == TextBox.TextProperty) Brain.Notes.Edit(note.Id, text.Text ?? ""); };
        var when = Make.Text(note.Date.Date == DateTime.Today ? $"Today {note.Date:t}" : note.Date.ToString("d MMM, ") + note.Date.ToString("t"), 11, Paint.Quiet, wrap: false);
        when.FontFamily = Paint.Mono;
        when.VerticalAlignment = VerticalAlignment.Center;
        Pill copy = null!;
        copy = Make.Button("Copy", () => { _ = Paster.Copy(text.Text ?? ""); copy.Label = "Copied"; });
        return new Border { Background = Paint.Tile, CornerRadius = new(26), Padding = new(18), Child = Make.Column(12, text, Make.Columns("*,Auto,Auto", 6, when, copy, Make.Button("Delete", () => Brain.Notes.Delete(note.Id)))) };
    }
}

sealed class WordsPage : PageView
{
    readonly TextBox say = Make.Box("When I say", "my address"), type = Make.Box("Type", "12 Example Street, London");
    bool does;
    string? problem;

    static readonly (string Say, string Type, bool Does)[] Ideas =
    [
        ("my email", "name@example.com", false), ("sign off", "Thanks, and speak soon.", false), ("on my way", "On my way now, there in ten minutes.", false),
        ("work mode", "put Edge on the left and Notepad on the right", true), ("big screen", "make this window full screen", true), ("quiet please", "mute", true), ("fresh page", "new tab", true),
    ];

    public WordsPage(Brain brain) : base(brain)
    {
        foreach (var box in new[] { say, type }) box.KeyDown += (_, e) => { if (e.Key == Key.Enter) Add(); };
        brain.Words.Changed += Rebuild;
    }

    void Add()
    {
        string s = say.Text?.Trim() ?? "", t = type.Text?.Trim() ?? "";
        if (s.Length == 0 || t.Length == 0) return;
        if (does && Command.Known(t) is null) { problem = "Yapyrus doesn’t know how to do that yet. Try something like “open Edge and put it on the left”."; Rebuild(); return; }
        problem = null;
        say.Text = type.Text = "";
        Brain.Words.Add(s, t, does);
    }

    protected override Control Build()
    {
        foreach (var c in new[] { say, type }) (c.Parent as Panel)?.Children.Remove(c);
        say.PlaceholderText = does ? "work mode" : "my address";
        type.PlaceholderText = does ? "open Edge and put it on the left" : "12 Example Street, London";
        var add = Make.Button("Add", Add, strong: true);
        add.VerticalAlignment = VerticalAlignment.Bottom;
        add.Margin = new(0, 0, 0, 3);
        var add1 = Make.Column(12,
            new Choices([("Type something", !does, () => { does = false; problem = null; Rebuild(); }), ("Do something", does, () => { does = true; problem = null; Rebuild(); })]),
            Make.Columns("*,*,Auto", 12, Make.Field("When I say", say), Make.Field(does ? "Do this" : "Type", type), add),
            problem is not null ? Make.Medium(problem, 13) : does ? Make.Caption("Write it the way you’d say it, without the name. Join up to five things with “and”. All the commands are in Settings.") : null);
        if (Room.IsWide)
        {
            add1.Children.Add(new Border { Child = Make.Line(), Margin = new(0, 6) });
            add1.Children.Add(Make.Text("Ideas to start from", 20, null, FontWeight.Light));
            foreach (var idea in Ideas)
            {
                var row = Make.Columns("150,*,Auto", 12, Make.Medium(idea.Say, 15), Make.Text(idea.Type, 14, Paint.Quiet, wrap: false), Make.Text("+", 16, Paint.Quiet));
                var press = new Plain { Content = new Border { Background = Brushes.Transparent, Padding = new(0, 9 * Room.Scale), Child = row }, HorizontalAlignment = HorizontalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Stretch };
                AutomationProperties.SetName(press, $"Use {idea.Say}");
                press.Click += (_, _) => { does = idea.Does; say.Text = idea.Say; type.Text = idea.Type; Rebuild(); };
                add1.Children.Add(press);
            }
        }

        var list = new StackPanel();
        if (Brain.Words.Entries.Count == 0) list.Children.Add(Make.Caption("Nothing added yet."));
        foreach (var entry in Brain.Words.Entries)
        {
            var row = Make.Columns("170,Auto,*,Auto", 12, Make.Medium(entry.Say), Make.Text(entry.IsCommand ? "does" : "types", 12, Paint.Quiet), Make.Text(entry.Type), Make.Button("Remove", () => Brain.Words.Remove(entry)));
            foreach (var c in row.Children) c.VerticalAlignment = VerticalAlignment.Center;
            row.Margin = new(0, 7);
            list.Children.Add(row);
        }
        Control adding = Make.Tile("Add", add1), yours = Make.Tile("Your words", list);
        Control body = Make.Column(12, adding, yours);
        if (Room.IsWide)
        {
            ((Panel)body).Children.Clear();
            body = Make.Columns("*,*", 12, adding, yours);
            body.MinHeight = Room.Height - 270;
        }
        return Make.Column(12, Make.Title("Words", "Fix a name it gets wrong, say a short phrase to type something longer, or make a command of your own."), body);
    }
}

sealed class FilesPage : PageView
{
    enum State { Idle, Working, Done, Failed }
    State state;
    string name = "", text = "";
    CancellationTokenSource? stop;
    readonly Progress progress = new();

    public FilesPage(Brain brain) : base(brain)
    {
        DragDrop.SetAllowDrop(this, true);
        AddHandler(DragDrop.DropEvent, (_, e) => { if (e.DataTransfer.TryGetFiles()?.FirstOrDefault()?.TryGetLocalPath() is { } path) Start(path); });
    }

    async void Start(string path)
    {
        if (state == State.Working) return;
        stop = new();
        var token = stop.Token;
        (state, name) = (State.Working, Path.GetFileName(path));
        progress.Done = 0;
        Rebuild();
        try
        {
            var sound = await Task.Run(() => Recorder.FromFile(path, token), token);
            var made = new List<string>();
            for (var at = 0; at < sound.Length;)
            {
                token.ThrowIfCancellationRequested();
                var cut = RollingText.Cut(sound, at) ?? sound.Length;
                var part = await Brain.Speech.Transcribe(sound[at..cut]);
                if (part.Length > 0) made.Add(part);
                at = cut;
                progress.Done = (double)at / sound.Length;
            }
            token.ThrowIfCancellationRequested();
            text = string.Join(' ', made);
            if (Settings.Current.TidyUp) text = TidyUp.Clean(text);
            state = text.Length > 0 ? State.Done : State.Failed;
            if (state == State.Failed) text = "No speech was found in that file.";
        }
        catch (OperationCanceledException) { state = State.Idle; }
        catch (Exception) { state = State.Failed; text = "That file couldn’t be read. Try an audio or video file such as MP3, M4A, WAV or MP4."; }
        Rebuild();
    }

    async void Choose()
    {
        if (TopLevel.GetTopLevel(this) is not { } top) return;
        var kinds = new FilePickerFileType("Recordings and videos") { Patterns = ["*.wav", "*.mp3", "*.m4a", "*.aac", "*.wma", "*.flac", "*.mp4", "*.mov", "*.m4v", "*.wmv"] };
        var picked = await top.StorageProvider.OpenFilePickerAsync(new() { FileTypeFilter = [kinds] });
        if (picked.FirstOrDefault()?.TryGetLocalPath() is { } path) Start(path);
    }

    protected override Control Build()
    {
        (progress.Parent as Panel)?.Children.Remove(progress);
        Control body;
        if (state == State.Working)
            body = Make.Tile("Listening", Make.Column(14, Make.Medium(name), progress, Make.Columns("*,Auto", 10, Make.Caption("Long recordings can take a few minutes."), Make.Button("Cancel", () => stop?.Cancel()))));
        else if (state == State.Done)
        {
            Pill copy = null!, keep = null!;
            copy = Make.Button("Copy", () => { _ = Paster.Copy(text); copy.Label = "Copied"; });
            keep = Make.Button("Save as note", () => { Brain.Notes.Add(text); keep.Label = "Saved"; keep.IsEnabled = false; });
            body = Make.Tile(name, Make.Column(16, new SelectableTextBlock { Text = text, FontSize = 14, LineHeight = 21, Foreground = Paint.Bright, TextWrapping = TextWrapping.Wrap }, Make.Row(8, copy, keep, Make.Button("Another file", () => { state = State.Idle; Rebuild(); }))));
        }
        else
        {
            var k = Room.Scale;
            var middle = Make.Column(18, new DotWave { Width = 300 * k, Height = 84 * k }, Make.Text("Drop a file here", 22 * k, null, FontWeight.Light), state == State.Failed ? Make.Text(text, 13) : null, Make.Button("Choose a file", Choose, strong: true));
            foreach (var c in middle.Children) c.HorizontalAlignment = HorizontalAlignment.Center;
            middle.VerticalAlignment = VerticalAlignment.Center;
            body = new Border { Background = Paint.Tile, CornerRadius = new(26), Padding = new(24), MinHeight = Math.Max(330, Room.Height - 270), Child = middle };
        }
        return Make.Column(12, Make.Title("Files", "Turn a recording or video into text. Nothing leaves your PC."), body);
    }

    sealed class DotWave : Control
    {
        public override void Render(DrawingContext c)
        {
            double pitch = Bounds.Width / 25;
            for (var x = 0; x < 25; x++)
                for (var y = 0; y < 7; y++)
                {
                    var reach = (0.35 + 0.65 * Math.Abs(Math.Sin(x * 0.62) * Math.Cos(x * 0.23))) * 0.5 * 7;
                    c.DrawEllipse(Math.Abs(y - 3) * 2 < Math.Max(1, reach) ? Brushes.White : Paint.White(0.1), null, new Point((x + 0.5) * pitch, (y + 0.5) * pitch), pitch * 0.29, pitch * 0.29);
                }
        }
    }

    sealed class Progress : Control
    {
        double done;
        public double Done { set { done = value; AutomationProperties.SetName(this, $"{value:P0} done"); InvalidateVisual(); } }
        protected override Size MeasureOverride(Size s) => new(0, 7);
        public override void Render(DrawingContext c)
        {
            var reached = (int)Math.Ceiling(done * 48);
            for (var i = 0; i < 48; i++) c.DrawEllipse(i < reached ? i == reached - 1 ? Paint.Red : Brushes.White : Paint.White(0.16), null, new Point(3.5 + i * (Bounds.Width - 7) / 47, 3.5), 3.5, 3.5);
        }
    }
}

/// Says plainly what Yapyrus can and can't do on Windows, and shows what it's doing right now.
sealed class PrivacyPage(Brain brain) : PageView(brain)
{
    static readonly (string File, string What)[] Code =
    [
        ("App/System/Keyboard.cs", "Which keys Yapyrus sees, and what it does with them."), ("App/System/Sound.cs", "The microphone. Sound stays in memory and is never written to a file."),
        ("App/System/Paster.cs", "Pasting, and putting your clipboard back."), ("Core/Listening.cs", "Listening to be woken, if you switch it on."),
        ("Core/Store.cs", "Everything that is saved, and deleting your words after 20 minutes."), ("Core/Assistant.cs", "The only code that uses a network, and only to reach AI apps on this PC."),
    ];

    int connections = -1;
    public override bool Showing { set { if (value) { connections = Network.Connections(); Rebuild(); } } }

    protected override Control Build()
    {
        var k = Room.Scale;
        var shown = Math.Max(0, connections);
        var live = Make.Tile("Internet connections right now", new Panel
        {
            Children =
            {
                Make.Column(14, new DotText(9 * k, 3 * k, shown == 0 ? Paint.Black : null) { Number = shown }, Make.Text(shown == 0 ? "Yapyrus isn’t connected to anything." : "That shouldn’t happen. Please report it.", 14, shown == 0 ? Paint.Black : null)),
                new Border { VerticalAlignment = VerticalAlignment.Bottom, Child = Again() },
            },
        }, shown == 0 ? Paint.Paper : Paint.Red);
        live.MinHeight = 230 * k;

        var saved = Make.Column(10);
        foreach (var file in Directory.Exists(Store.Folder) ? Directory.GetFiles(Store.Folder) : [])
        {
            var info = new FileInfo(file);
            saved.Children.Add(Make.Columns("*,Auto", 10, Make.Text(info.Name, 13, wrap: false), Make.Text(info.Length < 1024 ? $"{info.Length} bytes" : $"{info.Length / 1024} KB", 13, Paint.Quiet)));
        }
        if (saved.Children.Count == 0) saved.Children.Add(Make.Caption("Nothing yet."));
        saved.Children.Add(Make.Caption("Word counts, your notes, your words and your settings. Never your voice, and never what you dictated."));
        saved.Children.Add(Make.Button("Open the folder", () => { Directory.CreateDirectory(Store.Folder); Desktop.Browse(Store.Folder); }));

        Control Fact(string title, string detail) => Make.Column(3, Make.Medium(title), Make.Caption(detail));
        var facts = Make.Column(14,
            Fact("Microphone", Settings.Current.Claps || Settings.Current.WakeWords ? "On, because you chose to wake it by sound. It’s checked on this PC and thrown away, and rests when it’s locked." : "Only while you’re dictating."),
            Fact("Keyboard", "Windows can only show an app every key or none. Yapyrus looks for its own key, Enter and Esc, and ignores the rest. Nothing typed is kept."),
            Fact("Your files", "Only a recording you pick. Unlike on a Mac, Windows won’t let an app like this lock itself out of your files, so this is a promise you can check in the code."),
            Fact("Your clipboard", "Used for a moment to paste, then put back. Windows is asked not to keep it in clipboard history."));

        var code = Make.Column(4);
        foreach (var (file, what) in Code)
        {
            var row = Make.Column(3, Make.Medium(Path.GetFileName(file), 13), Make.Caption(what));
            ((TextBlock)row.Children[0]).FontFamily = Paint.Mono;
            var press = new Plain { Content = new Border { Background = Brushes.Transparent, Padding = new(0, 7 * k), Child = row } };
            AutomationProperties.SetName(press, $"Read {Path.GetFileName(file)}");
            press.Click += (_, _) => Desktop.Browse($"{Brain.Site}/blob/main/windows/{file}");
            code.Children.Add(press);
        }
        code.Children.Add(Make.Button("Open on GitHub", () => Desktop.Browse(Brain.Site), strong: true));

        var store = Make.Tile("Everything it has saved", saved);
        // The second one takes up whatever height is left.
        var pair = new Grid { RowDefinitions = new("Auto,*"), RowSpacing = 12, Children = { live, store } };
        Grid.SetRow(store, 1);
        Control left = pair, middle = Make.Tile("What it uses", facts), right = Make.Tile("Read the code", code);
        Control body;
        if (Room.IsWide) { body = Make.Columns("*,*,*", 12, left, middle, right); body.MinHeight = Room.Height - 270; }
        else body = Make.Column(12, Make.Columns("*,*", 12, left, middle), right);
        return Make.Column(12, Make.Title("Don’t take our word for it", "Everything Yapyrus uses, everything it has saved, and the code that does it."), body);
    }

    Control Again()
    {
        var b = new Border { CornerRadius = new(15), Padding = new(13, 7), Background = new SolidColorBrush(Color.FromArgb(28, 0, 0, 0)), HorizontalAlignment = HorizontalAlignment.Left, Child = Make.Text("Check again", 12, connections <= 0 ? Paint.Black : null, FontWeight.Medium) };
        var press = new Plain { Content = b, HorizontalAlignment = HorizontalAlignment.Left };
        AutomationProperties.SetName(press, "Check again");
        press.Click += (_, _) => { connections = Network.Connections(); Rebuild(); };
        return press;
    }
}
