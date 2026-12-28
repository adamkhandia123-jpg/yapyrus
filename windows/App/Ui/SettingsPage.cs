using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;

namespace Yapyrus.Ui;

sealed class SettingsPage(Brain brain, Action welcomeAgain) : PageView(brain)
{
    static Settings Set => Settings.Current;
    string? model;
    bool looked;

    public static string NameOf(TalkKey key) => key switch { TalkKey.RightAlt => "right Alt", TalkKey.RightShift => "right Shift", TalkKey.LeftAlt => "left Alt", _ => "right Ctrl" };
    static string Capital(string s) => char.ToUpperInvariant(s[0]) + s[1..];
    static readonly (Look Look, string Name, string Detail)[] Looks =
    [
        (Look.Pill, "Pill", "Drops in at the top of the screen."), (Look.Bottom, "Bottom bar", "Rises from the bottom of the screen."),
        (Look.Cursor, "By your cursor", "Pops up beside your text cursor. In apps that don’t share where that is, it uses the pill."),
        (Look.Orb, "Corner orb", "A small round button in the corner."), (Look.Edge, "Screen edge", "The whole screen’s edge glows as you speak."),
    ];

    void Keep(Action change, bool redraw = false) { change(); Set.Save(); Brain.ListenToWake(); if (redraw) Rebuild(); }

    async void LookForModel()
    {
        looked = true;
        model = await LocalAI.Model(Set.Model);
        Rebuild();
    }

    public override bool Showing { set { if (value && !looked && Brain.LooksForModels) LookForModel(); } }

    protected override Control Build()
    {
        Choices Pick<T>(IEnumerable<(T Value, string Name)> options, T now, Action<T> pick) where T : notnull =>
            new(options.Select(o => (o.Name, o.Value.Equals(now), (Action)(() => pick(o.Value)))).ToArray());
        TextBox Text(string label, string example, string now, Action<string> change)
        {
            var box = Make.Box(label, example, now);
            box.MaxWidth = 300;
            box.HorizontalAlignment = HorizontalAlignment.Left;
            box.Width = 300;
            box.PropertyChanged += (_, e) => { if (e.Property == TextBox.TextProperty) { change(box.Text ?? ""); Set.Save(); } };
            return box;
        }

        var key = Make.Tile("Your key", Make.Column(14,
            Pick(Enum.GetValues<TalkKey>().Select(k => (k, Capital(NameOf(k)))), Set.Key, k => Keep(() => Set.Key = k, true)),
            Make.Row(12, Make.Medium("Two taps"), Pick([(DoubleTap.Note, "Save a note"), (DoubleTap.Assistant, "Ask or command"), (DoubleTap.Nothing, "Nothing")], Set.Twice, t => Keep(() => Set.Twice = t))),
            Make.Caption($"Tap {NameOf(Set.Key)} to start. While you’re talking, Enter sends, {NameOf(Set.Key)} pastes, and Esc cancels.")));

        var start = Make.Tile("Starting up", Make.Switch("Open when I sign in", "So your key works as soon as your PC starts. It opens quietly by the clock.", OperatingSystem.IsWindows() && Desktop.OpensAtLogin, on => Desktop.OpensAtLogin = on));

        var looks = new Avalonia.Controls.Primitives.UniformGrid { Columns = 5, ColumnSpacing = 10 };
        foreach (var look in Looks)
        {
            var on = Set.Look == look.Look;
            var name = Make.Text(look.Name, 12, null, FontWeight.Medium, wrap: false);
            name.HorizontalAlignment = HorizontalAlignment.Center;
            var face = new Border
            {
                Background = Paint.White(on ? 0.16 : 0.04), BorderBrush = on ? Paint.White(0.9) : Brushes.Transparent, BorderThickness = new(1.5), CornerRadius = new(17), Padding = new(7, 7, 7, 9),
                Child = Make.Column(8, new TinyScreen(look.Look, on) { Height = 66 }, name),
            };
            var press = new Plain { Content = face, HorizontalAlignment = HorizontalAlignment.Stretch, HorizontalContentAlignment = HorizontalAlignment.Stretch };
            AutomationProperties.SetName(press, look.Name);
            press.Click += (_, _) => Keep(() => Set.Look = look.Look, true);
            looks.Children.Add(press);
        }
        var where = Make.Tile("Where it appears", Make.Column(12, looks, Make.Caption(Looks.First(l => l.Look == Set.Look).Detail)));

        var app = LocalAI.Apps.First(a => a.Id == Set.Model).Name;
        var rewrite = Make.Tile("Rewriting and answers", Make.Column(12,
            Pick(LocalAI.Apps.Select(a => (a.Id, a.Name)), Set.Model, id => { Keep(() => Set.Model = id); model = null; LookForModel(); }),
            Make.Caption(model is not null ? $"Ready. Using {model} in {app}, on this PC." : $"This part needs a model of your own. Get {app}, start its local server, and Yapyrus will use it. Everything else works without it.")));

        var phrase = Set.Phrase;
        var wake = Make.Tile("Wake it by voice", Make.Column(14,
            Make.Caption("These keep the microphone on, so Windows shows its microphone icon. Everything is checked on this PC and thrown away, and it rests when your PC is locked."),
            Make.Switch("Say your own wake words", $"Then carry on: “{phrase}, what time is it?”", Set.WakeWords, on => Keep(() => Set.WakeWords = on, true)),
            Set.WakeWords ? Make.Field("Wake words", Text("Wake words", "Wake up", Set.WakePhrase, t => Set.WakePhrase = t)) : null,
            Make.Switch("Clap twice", "Then just talk. It stops listening when you do.", Set.Claps, on => Keep(() => Set.Claps = on))));

        var update = Make.Tile("Your update", Make.Column(12, Make.Caption("Say “Wake up, daddy’s home” or “What’s happening today?” to hear the time, how much you’ve dictated and your battery."), Make.Button("Hear it now", Brain.Dictation.Brief)));
        var tidy = Make.Tile("Tidy-up", Make.Switch("Take out ums, stumbles and corrections", "“Um, let’s meet at 2, actually 3” becomes “Let’s meet at 3”.", Set.TidyUp, on => Keep(() => Set.TidyUp = on)));

        var called = Set.CalledName;
        var examples = new Grid { ColumnDefinitions = new("3*,2*"), ColumnSpacing = 20, RowSpacing = 8 };
        foreach (var (say, does) in new[]
        {
            ("open Edge", "Opens an app"), ("put Edge on the left and Notepad on the right", "Arranges your windows"), ("click Send", "Presses a button by its name"),
            ("what’s happening today?", "Tells you about your day, out loud"), ("make this shorter", "Rewrites the text you’ve selected"), ("search for train times", "Searches the web in your browser"),
            ("undo that", "Also copy, paste, cut, redo and select all"), ("volume down", "Also mute, play, pause and next song"),
        })
        {
            examples.RowDefinitions.Add(new(GridLength.Auto));
            Control a = Make.Medium($"{called}, {say}", 13), b = Make.Caption(does);
            Grid.SetRow(a, examples.RowDefinitions.Count - 1);
            Grid.SetRow(b, examples.RowDefinitions.Count - 1);
            Grid.SetColumn(b, 1);
            examples.Children.Add(a);
            examples.Children.Add(b);
        }
        var commands = Make.Tile("Voice commands", Make.Column(14,
            Make.Switch($"Start with “{called}” to give a command", "Anything it doesn’t recognise is typed as normal. Add commands of your own in Words.", Set.Commands, on => Keep(() => Set.Commands = on)),
            Make.Field("What to call it", Text("What to call it", Command.UsualName, Set.Name, t => Set.Name = t)), examples));

        var last = Make.Row(10, Make.Button("Show the welcome again", welcomeAgain), Make.Button("Report a problem", () => Desktop.Browse(Brain.Site + "/issues/new/choose")));
        last.HorizontalAlignment = HorizontalAlignment.Center;
        last.Margin = new(0, 6, 0, 0);
        var title = Make.Title("Settings", "Changes apply the next time you dictate.");
        if (!Room.IsWide) return Make.Column(12, title, key, start, where, rewrite, wake, update, tidy, commands, last);
        return Make.Column(12, title, Make.Columns("*,*", 12, Make.Column(12, key, where, rewrite, start, tidy), Make.Column(12, wake, update, commands)), last);
    }
}

/// A tiny screen showing where Yapyrus will appear.
sealed class TinyScreen(Look look, bool lively) : Control
{
    public override void Render(DrawingContext c)
    {
        var all = new Rect(Bounds.Size);
        using var clip = c.PushClip(new RoundedRect(all, 10));
        var sky = Paint.Sky(12);
        c.FillRectangle(new LinearGradientBrush { StartPoint = new(0, 0, RelativeUnit.Relative), EndPoint = new(0, 1, RelativeUnit.Relative), GradientStops = { new(sky[0], 0), new(sky[2], 1) } }, all);
        double w = lively ? 62 : 36, h = lively ? 18 : 9, x = (all.Width - w) / 2;
        switch (look)
        {
            case Look.Pill: c.DrawRectangle(Brushes.Black, null, new Rect(x, 7, w, h), h / 2, h / 2); break;
            case Look.Bottom: c.DrawRectangle(Brushes.Black, null, new Rect(x, all.Height - h - 8, w, h), h / 2, h / 2); break;
            case Look.Cursor:
                c.DrawRectangle(Paint.White(0.85), null, all.Deflate(new Thickness(12, 10)), 5, 5);
                c.DrawRectangle(new SolidColorBrush(Color.FromArgb(70, 0, 0, 0)), null, new Rect(20, 18, 24, 3), 1.5, 1.5);
                c.FillRectangle(Brushes.Black, new Rect(48, 14, 1.5, 10));
                c.DrawRectangle(Brushes.Black, null, new Rect(34, 28, lively ? 42 : 26, lively ? 15 : 9), 7, 7);
                break;
            case Look.Orb: var r = lively ? 14 : 8; c.DrawEllipse(Brushes.Black, null, new Point(all.Width - r - 8, all.Height - r - 8), r, r); break;
            case Look.Edge: c.DrawRectangle(null, new Pen(Paint.Red, lively ? 6 : 3), all.Deflate(lively ? 3 : 1.5), 9, 9); break;
        }
    }
}
