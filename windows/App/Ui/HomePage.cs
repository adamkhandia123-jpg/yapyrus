using System.Globalization;
using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;

namespace Yapyrus.Ui;

sealed class HomePage : PageView
{
    static readonly CultureInfo British = CultureInfo.GetCultureInfo("en-GB");
    readonly DotSky sky = new();
    readonly Dial dial = new();
    readonly DotChart chart = new();
    bool showing;

    public HomePage(Brain brain) : base(brain)
    {
        brain.Refreshed += () => { if (IsVisible) Rebuild(); else stale = true; };
        brain.History.Changed += () => { if (IsVisible) Rebuild(); else stale = true; };
    }

    bool stale;
    public override bool Showing { set { showing = value; sky.Moving = value; if (value && stale) { stale = false; Rebuild(); } } }
    public int? Hour { set => sky.Hour = value; }

    /// The dial sweeps up from zero whenever the window opens, and the chart fills in.
    public void Sweep() { dial.Sweep(); chart.Fill(); }
    public void Settle() { dial.Speed = Brain.Summary.WordsPerMinute; chart.Progress = 1; }

    static void Free(Control c) { switch (c.Parent) { case Panel p: p.Children.Remove(c); break; case Decorator d: d.Child = null; break; } }

    protected override Control Build()
    {
        var s = Brain.Summary;
        var k = Room.Scale;
        foreach (var c in new Control[] { sky, dial, chart }) Free(c);
        sky.Moving = showing;
        dial.Scale = k; dial.Goal = s.WordsPerMinute;
        chart.Show(s.LastDays, k);

        var words = new DotText(8.4 * k, 2.8 * k) { Number = s.Words, Margin = new(0, 18 * k, 0, 0) };
        var label = Make.Text("WORDS DICTATED", 11 * Math.Min(k, 1.25), Paint.White(0.85), FontWeight.Medium);
        label.FontFamily = Paint.Mono;
        var today = Make.Text($"{s.Today.ToString("N0", British)} today, {s.ThisWeek.ToString("N0", British)} this week", 15 * k, null, FontWeight.Medium);
        today.Margin = new(0, 14 * k, 0, 0);
        var hint = new Border { Background = new SolidColorBrush(Color.FromArgb(115, 0, 0, 0)), CornerRadius = new(15), Padding = new(12, 7), Child = Make.Text($"Tap {SettingsPage.NameOf(Settings.Current.Key)} to talk{(Settings.Current.Twice == DoubleTap.Note ? ", twice for a note" : "")}", 12, null, FontWeight.Medium, wrap: false) };
        var buttons = Make.Row(8, Make.Button("Open notes", () => Brain.Show(Page.Notes), strong: true), hint);
        buttons.VerticalAlignment = VerticalAlignment.Bottom;
        var hero = new Border { CornerRadius = new(26), ClipToBounds = true, Child = new Panel { Children = { sky, new Panel { Margin = new(20 * k), Children = { new StackPanel { Children = { label, words, today } }, buttons } } } } };

        var top = Make.Columns($"*,{(260 * k).ToString(CultureInfo.InvariantCulture)}", 12, hero, dial);
        top.Height = 260 * k;

        var streak = new Panel
        {
            Children =
            {
                Make.Column(12, new DotText(9 * k, 3 * k) { Number = s.Streak }, Make.Text(s.Streak == 1 ? "day in a row" : "days in a row", 14 * k, null, FontWeight.Medium)),
                Week(s, k),
            },
        };
        var minutes = (int)(s.SecondsSaved / 60);
        Control Figure(int n, string unit)
        {
            var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6 };
            var name = Make.Text(unit, 20 * k, Paint.Black, FontWeight.Light);
            name.VerticalAlignment = VerticalAlignment.Bottom;
            row.Children.Add(new DotText(6.4 * k, 2.1 * k, Paint.Black) { Number = n });
            row.Children.Add(name);
            return row;
        }
        var against = Make.Text("against typing at 40 words a minute", 11 * Math.Min(k, 1.3), Paint.PaperQuiet);
        against.VerticalAlignment = VerticalAlignment.Bottom;
        var saved = new Panel { Children = { Make.Column(12, Figure(minutes / 60, "h"), Figure(minutes % 60, "m")), against } };
        var side = (176 * k).ToString(CultureInfo.InvariantCulture);
        var middle = Make.Columns($"*,{side},{side}", 12, Make.Tile("Last 30 days", chart), Make.Tile("Streak", streak, Paint.Red), Make.Tile("Time saved", saved, Paint.Paper));
        middle.Height = 250 * k;

        var bottom = Make.Columns("*,*", 12, Make.Tile("Top apps", TopApps(s, k)), Make.Tile("Last 20 minutes", Recent(k)));
        bottom.MinHeight = Math.Max(0, Room.Height - 32 - 104 - 510 * k - 24 - 30);
        var promise = Make.Text("Everything happens on this PC. Your voice is never saved or sent anywhere.", 12, Paint.Quiet);
        promise.HorizontalAlignment = HorizontalAlignment.Center;
        return Make.Column(12, Notice(), top, middle, bottom, promise);
    }

    Control? Notice()
    {
        if (OperatingSystem.IsWindows() && (!Brain.Speech.IsThere || Brain.ModelFailed))
            return Make.Tile("Something’s missing", Make.Text("The speech model isn’t here. Download Yapyrus again, and extract the whole folder before opening it."), Paint.Red);
        if (OperatingSystem.IsWindows() && !Brain.Keyboard.IsRunning)
            return Make.Tile("The key isn’t working", Make.Text("Windows didn’t let Yapyrus notice its key. Quit it from the icon by the clock, then open it again."), Paint.Red);
        return null;
    }

    static Control Week(Summary s, double k)
    {
        var row = new Avalonia.Controls.Primitives.UniformGrid { Rows = 1, VerticalAlignment = VerticalAlignment.Bottom };
        foreach (var day in s.LastDays.TakeLast(7))
        {
            var letter = Make.Text(day.Date.ToString("ddd", British)[..1], 10);
            letter.FontFamily = Paint.Mono;
            letter.HorizontalAlignment = HorizontalAlignment.Center;
            row.Children.Add(Make.Column(5, new Avalonia.Controls.Shapes.Ellipse { Width = 10 * k, Height = 10 * k, Fill = Paint.White(day.Words == 0 ? 0.28 : 1), HorizontalAlignment = HorizontalAlignment.Center }, letter));
        }
        return row;
    }

    Control TopApps(Summary s, double k)
    {
        if (s.TopApps.Count == 0) return Make.Caption("Apps you dictate into will appear here.");
        var list = new StackPanel();
        for (var i = 0; i < s.TopApps.Count; i++)
        {
            var app = s.TopApps[i];
            if (i > 0) list.Children.Add(Make.Line());
            var name = Make.Text(app.App, 14, null, FontWeight.Medium, wrap: false);
            var count = Make.Text(app.Words.ToString("N0", British), 14, wrap: false);
            count.HorizontalAlignment = HorizontalAlignment.Right;
            var bar = new Share(app.Share, i == 0 ? Paint.Red : Brushes.White);
            foreach (var c in new Control[] { name, count, bar }) c.VerticalAlignment = VerticalAlignment.Center;
            var row = Make.Columns(Room.IsWide ? "150,*,64" : "120,*,56", 10, name, bar, count);
            row.Margin = new(0, 10 * k);
            list.Children.Add(row);
        }
        return list;
    }

    bool all;
    Control Recent(double k)
    {
        var entries = Brain.History.Entries;
        var few = k > 1.15 ? 5 : 3;
        var list = Make.Column(12);
        if (entries.Count == 0) list.Children.Add(Make.Text("Nothing here right now."));
        foreach (var entry in all ? entries : entries.Take(few))
        {
            var text = Make.Text(entry.Text);
            text.MaxLines = 2;
            text.TextTrimming = TextTrimming.CharacterEllipsis;
            var when = Make.Text($"{entry.Date:t}{(entry.App is null ? "" : "  " + entry.App)}", 11, Paint.Quiet, wrap: false);
            Pill copy = null!;
            copy = Make.Button("Copy", () => { _ = Paster.Copy(entry.Text); copy.Label = "Copied"; });
            copy.VerticalAlignment = VerticalAlignment.Top;
            list.Children.Add(Make.Columns("*,Auto", 10, Make.Column(2, text, when), copy));
        }
        if (entries.Count > 0)
        {
            var clear = Make.Button("Delete all now", Brain.History.Clear);
            list.Children.Add(Make.Row(8, entries.Count > few ? Make.Button(all ? "Show fewer" : $"Show all {entries.Count}", () => { all = !all; Rebuild(); }) : null, clear));
        }
        list.Children.Add(Make.Caption("Your words are deleted after 20 minutes. Audio is never saved."));
        return list;
    }
}

sealed class Share(double part, IBrush color) : Control
{
    protected override Size MeasureOverride(Size s) => new(0, 5);
    public override void Render(DrawingContext c)
    {
        c.DrawRectangle(Paint.White(0.1), null, new Rect(Bounds.Size), 2.5, 2.5);
        c.DrawRectangle(color, null, new Rect(0, 0, Math.Max(5, Bounds.Width * part), Bounds.Height), 2.5, 2.5);
    }
}

/// Speaking speed on a round dial, from 0 to 200 words a minute.
sealed class Dial : Panel
{
    readonly DotText number = new(5.4, 1.8) { HorizontalAlignment = HorizontalAlignment.Center };
    readonly TextBlock caption = Make.Text("words a minute", 12, Paint.Quiet);
    readonly Face face;
    double speed, scale = 1, goal;
    Action stop = () => { };

    public Dial()
    {
        caption.HorizontalAlignment = HorizontalAlignment.Center;
        face = new Face(this);
        Children.Add(face);
        Children.Add(new StackPanel { Spacing = 10, VerticalAlignment = VerticalAlignment.Center, Children = { number, caption } });
        number.Number = 0;
    }

    public double Scale { set { scale = value; number.Size(5.4 * value, 1.8 * value); caption.FontSize = 12 * value; face.InvalidateVisual(); } }
    public double Speed { get => speed; set { speed = value; number.Number = Math.Max(0, value); face.InvalidateVisual(); } }
    public double Goal { set { if (goal == value) return; goal = value; AutomationProperties.SetName(this, $"Speaking speed, {value:0} words a minute"); var from = speed; Run(from); } }
    public void Sweep() { Speed = 0; Run(0); }
    void Run(double from) { stop(); if (TopLevel.GetTopLevel(this) is null) return; stop = Motion.Run(this, 1.5, Motion.Spring, t => Speed = from + (goal - from) * t); }
    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e) { base.OnAttachedToVisualTree(e); if (Math.Abs(speed - goal) > 0.5) Run(speed); }

    sealed class Face(Dial dial) : Control
    {
        public override void Render(DrawingContext c)
        {
            double size = Math.Min(Bounds.Width, Bounds.Height), k = dial.scale, speed = dial.speed;
            var middle = new Point(Bounds.Width / 2, Bounds.Height / 2);
            c.DrawEllipse(Paint.Tile, null, middle, size / 2, size / 2);
            Point At(double degrees, double r) => new(middle.X + Math.Cos(degrees * Math.PI / 180) * r, middle.Y + Math.Sin(degrees * Math.PI / 180) * r);
            var reached = Math.Clamp(speed / 200, 0, 1) * 60;
            Pen lit = new(Brushes.White, 2.5 * k, lineCap: PenLineCap.Round), dim = new(Paint.White(0.18), 2.5 * k, lineCap: PenLineCap.Round);
            for (var i = 0; i <= 60; i++)
            {
                double angle = 135 + 270 * i / 60.0, outer = size / 2 - 16 * k;
                c.DrawLine(i <= reached ? lit : dim, At(angle, outer - (i % 15 == 0 ? 18 : 11) * k), At(angle, outer));
            }
            c.DrawEllipse(Paint.Red, null, At(135 + 270 * Math.Clamp(speed / 200, 0, 1), size / 2 - 46 * k), 6 * k, 6 * k);
        }
    }
}

/// Each day is a column of dots. They fill in from left to right, and today is red.
sealed class DotChart : DockPanel
{
    static readonly CultureInfo British = CultureInfo.GetCultureInfo("en-GB");
    static readonly IBrush Off = Paint.White(0.07), Dim = Paint.White(0.4);
    readonly TextBlock count = Make.Text("0", 22, null, FontWeight.Light), what = Make.Text("words today", 13, Paint.Quiet);
    readonly Dots dots;
    IReadOnlyList<Summary.Day> days = [];
    int? hovered;
    double progress;

    public DotChart()
    {
        dots = new(this);
        what.VerticalAlignment = VerticalAlignment.Bottom;
        what.Margin = new(0, 0, 0, 3);
        var line = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, Margin = new(0, 0, 0, 12), Children = { count, what } };
        SetDock(line, Avalonia.Controls.Dock.Top);
        Children.Add(line);
        Children.Add(dots);
    }

    public double Progress { set { progress = value; dots.InvalidateVisual(); } }
    public void Fill() => Motion.Run(this, 1.3, Motion.Ease, t => Progress = t);
    public void Show(IReadOnlyList<Summary.Day> days, double scale) { this.days = days; count.FontSize = 22 * scale; Label(); dots.InvalidateVisual(); if (progress == 0 && TopLevel.GetTopLevel(this) is null) progress = 1; }

    void Label()
    {
        if (days.Count == 0) return;
        var day = days[hovered ?? days.Count - 1];
        count.Text = day.Words.ToString("N0", British);
        what.Text = hovered is null || hovered == days.Count - 1 ? "words today" : $"words on {day.Date.ToString("dddd d MMMM", British)}";
    }

    sealed class Dots : Control
    {
        readonly DotChart chart;
        public Dots(DotChart chart)
        {
            this.chart = chart;
            PointerMoved += (_, e) => Hover((int)(e.GetPosition(this).X / Bounds.Width * chart.days.Count));
            PointerExited += (_, _) => Hover(null);
        }

        void Hover(int? day)
        {
            if (day is { } d && (d < 0 || d >= chart.days.Count)) day = null;
            if (day == chart.hovered) return;
            chart.hovered = day;
            chart.Label();
            InvalidateVisual();
        }

        public override void Render(DrawingContext c)
        {
            c.FillRectangle(Brushes.Transparent, new Rect(Bounds.Size)); // so the pointer is noticed between dots
            const int rows = 10;
            var days = chart.days;
            if (days.Count == 0) return;
            double most = Math.Max(1, days.Max(d => d.Words)), w = Bounds.Width / days.Count, h = Bounds.Height / rows, r = Math.Min(w, h) * 0.36;
            for (var x = 0; x < days.Count; x++)
            {
                var arrived = Math.Clamp(chart.progress * 1.7 - 0.7 * x / days.Count, 0, 1);
                var filled = days[x].Words == 0 ? 0 : Math.Round(Math.Max(1, days[x].Words / most * rows) * arrived);
                var on = x == days.Count - 1 ? Paint.Red : chart.hovered is not null && chart.hovered != x ? Dim : Brushes.White;
                for (var y = 0; y < rows; y++) c.DrawEllipse(y < filled ? on : Off, null, new Point((x + 0.5) * w, Bounds.Height - (y + 0.5) * h), r, r);
            }
        }
    }
}
