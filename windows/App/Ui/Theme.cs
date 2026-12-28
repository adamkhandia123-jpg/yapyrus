using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Controls.Primitives;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;

namespace Yapyrus.Ui;

/// Near-black, a mosaic of tiles, round dots, and one red. The same as on the Mac.
static class Paint
{
    static Color Grey(double white, double alpha = 1) => new((byte)(alpha * 255), (byte)(white * 255), (byte)(white * 255), (byte)(white * 255));
    public static IBrush White(double alpha) => new SolidColorBrush(Grey(1, alpha)).ToImmutable();
    public static readonly IBrush Ink = new SolidColorBrush(Grey(0.035)).ToImmutable(), Tile = new SolidColorBrush(Grey(0.095)).ToImmutable(),
        Paper = new SolidColorBrush(Color.FromRgb(240, 240, 235)).ToImmutable(), Red = new SolidColorBrush(Color.FromRgb(214, 26, 33)).ToImmutable(),
        Quiet = White(0.66), Bright = Brushes.White, Black = new SolidColorBrush(Grey(0.06)).ToImmutable(), PaperQuiet = new SolidColorBrush(Grey(0.06, 0.7)).ToImmutable();
    public static readonly FontFamily Font = new("fonts:Inter#Inter"), Mono = new("Cascadia Mono, Consolas, Menlo, monospace");

    public static Color[] Sky(int hour) => hour switch
    {
        >= 5 and < 8 => [Color.FromRgb(52, 40, 84), Color.FromRgb(148, 74, 84), Color.FromRgb(196, 104, 72)],
        >= 8 and < 17 => [Color.FromRgb(16, 58, 128), Color.FromRgb(34, 96, 168), Color.FromRgb(62, 132, 188)],
        >= 17 and < 20 => [Color.FromRgb(38, 28, 82), Color.FromRgb(132, 48, 92), Color.FromRgb(198, 84, 62)],
        _ => [Color.FromRgb(8, 10, 26), Color.FromRgb(16, 22, 54), Color.FromRgb(34, 40, 86)],
    };

    /// Follows the "Animation effects" switch in Windows settings.
    public static bool Still { get; set; }
}

/// Runs a change smoothly, once a frame, and stops completely when it's done.
static class Motion
{
    public static double Spring(double t) => t >= 1 ? 1 : 1 - Math.Exp(-6.2 * t) * (Math.Cos(7.5 * t) + 0.55 * Math.Sin(7.5 * t));
    public static double Ease(double t) => 1 - Math.Pow(1 - Math.Clamp(t, 0, 1), 3);

    public static Action Run(Visual on, double seconds, Func<double, double> curve, Action<double> change, Action? done = null)
    {
        if (Paint.Still || TopLevel.GetTopLevel(on) is not { } top) { change(1); done?.Invoke(); return () => { }; }
        var going = true;
        TimeSpan? start = null;
        void Frame(TimeSpan now)
        {
            if (!going) return;
            start ??= now;
            var t = (now - start.Value).TotalSeconds / seconds;
            change(t >= 1 ? 1 : curve(t));
            if (t < 1) top.RequestAnimationFrame(Frame); else { going = false; done?.Invoke(); }
        }
        top.RequestAnimationFrame(Frame);
        return () => going = false;
    }
}

/// Short ways to make the pieces every page is built from.
static class Make
{
    public static TextBlock Text(string text, double size = 14, IBrush? color = null, FontWeight weight = FontWeight.Normal, bool wrap = true) =>
        new() { Text = text, FontSize = size, Foreground = color ?? Paint.Bright, FontWeight = weight, TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, TextTrimming = wrap ? TextTrimming.None : TextTrimming.CharacterEllipsis };
    public static TextBlock Caption(string text) => Text(text, 12, Paint.Quiet);
    public static TextBlock Medium(string text, double size = 14) => Text(text, size, null, FontWeight.Medium);

    public static StackPanel Column(double gap, params Control?[] items) => Stack(Orientation.Vertical, gap, items);
    public static StackPanel Row(double gap, params Control?[] items) => Stack(Orientation.Horizontal, gap, items);
    static StackPanel Stack(Orientation way, double gap, Control?[] items)
    {
        var s = new StackPanel { Orientation = way, Spacing = gap };
        foreach (var i in items) if (i is not null) { if (way == Orientation.Horizontal) i.VerticalAlignment = VerticalAlignment.Center; s.Children.Add(i); }
        return s;
    }

    /// Columns written as in "*,260" and filled from left to right.
    public static Grid Columns(string widths, double gap, params Control[] items)
    {
        var g = new Grid { ColumnDefinitions = new(widths), ColumnSpacing = gap };
        for (var i = 0; i < items.Length; i++) { Grid.SetColumn(items[i], i); g.Children.Add(items[i]); }
        return g;
    }

    public static Border Tile(string title, Control content, IBrush? fill = null)
    {
        var paper = fill == Paint.Paper;
        var label = Text(title.ToUpperInvariant(), 11, paper ? Paint.PaperQuiet : fill == Paint.Red ? Paint.White(0.9) : Paint.Quiet, FontWeight.Medium);
        label.FontFamily = Paint.Mono;
        AutomationProperties.SetHeadingLevel(label, 2);
        var body = new DockPanel();
        DockPanel.SetDock(label, Avalonia.Controls.Dock.Top);
        label.Margin = new(0, 0, 0, 12);
        body.Children.Add(label);
        body.Children.Add(content);
        return new Border { Background = fill ?? Paint.Tile, CornerRadius = new(26), Padding = new(18), Child = body };
    }

    public static Pill Button(string text, Action press, bool strong = false) { var p = new Pill(text, strong); p.Click += (_, _) => press(); return p; }

    public static Control Title(string title, string detail) =>
        new StackPanel { Spacing = 8, Margin = new(0, 0, 0, 10), Children = { Text(title, 40, null, FontWeight.Light), new TextBlock { Text = detail, FontSize = 14, Foreground = Paint.Quiet, TextWrapping = TextWrapping.Wrap, MaxWidth = 820, HorizontalAlignment = HorizontalAlignment.Left } } };

    public static TextBox Box(string label, string example, string text = "", double size = 14)
    {
        var b = new TextBox
        {
            Text = text, PlaceholderText = example, PlaceholderForeground = Paint.White(0.95), FontSize = size, Foreground = Paint.Bright, CaretBrush = Paint.Bright,
            Background = Paint.White(0.07), BorderThickness = new(0), CornerRadius = new(12), Padding = new(12, 8),
        };
        AutomationProperties.SetName(b, label);
        return b;
    }

    public static Control Field(string label, TextBox box) => Column(6, Caption(label), box);
    public static Border Line() => new() { Height = 1, Background = Paint.White(0.1) };

    public static Control Switch(string title, string detail, bool on, Action<bool> change)
    {
        var s = new Flick { On = on };
        AutomationProperties.SetName(s, title);
        s.Changed += change;
        var words = Column(4, Medium(title), Caption(detail));
        return Columns("*,Auto", 16, words, s);
    }

    /// Spread down or across, depending on how much room there is.
    public static void Place(this Panel panel, params Control[] items) { panel.Children.Clear(); panel.Children.AddRange(items); }
}

/// A rounded button that dips when pressed.
sealed class Pill : Button
{
    protected override Type StyleKeyOverride => typeof(ContentControl);
    readonly bool strong;
    /// Solid enough to read over a picture.
    public bool OverPicture { set { if (value) { over = Plate; ((Border)Content!).Background = over; } } }
    static readonly IBrush Plate = new SolidColorBrush(Color.FromArgb(158, 0, 0, 0)).ToImmutable();
    IBrush? over;
    public string Label { set => ((TextBlock)((Border)Content!).Child!).Text = value; }

    public Pill(string text, bool strong = false)
    {
        this.strong = strong;
        Focusable = true;
        Cursor = new(StandardCursorType.Hand);
        HorizontalAlignment = HorizontalAlignment.Left;
        var label = new TextBlock { Text = text, FontSize = 12, FontWeight = FontWeight.Medium, Foreground = strong ? Brushes.Black : Paint.Bright };
        Content = new Border { CornerRadius = new(15), Padding = new(13, 7), Background = strong ? Paint.Paper : Paint.White(0.12), Child = label, RenderTransformOrigin = RelativePoint.Center };
        AutomationProperties.SetName(this, text);
        PropertyChanged += (_, e) =>
        {
            var face = (Border)Content!;
            if (e.Property == IsPressedProperty) face.RenderTransform = IsPressed ? new ScaleTransform(0.94, 0.94) : null;
            if (e.Property == IsPointerOverProperty || e.Property == IsFocusedProperty) face.Background = this.strong ? Paint.Paper : over ?? Paint.White(IsPointerOver || IsKeyboardFocusWithin && IsFocused ? 0.2 : 0.12);
            if (e.Property == IsEnabledProperty) Opacity = IsEnabled ? 1 : 0.4;
        };
    }
}

/// An on and off switch.
sealed class Flick : Control
{
    double at;
    bool on;
    public event Action<bool>? Changed;
    public bool On { get => on; set { on = value; at = value ? 1 : 0; InvalidateVisual(); } }

    public Flick() { Width = 46; Height = 26; Focusable = true; Cursor = new(StandardCursorType.Hand); VerticalAlignment = VerticalAlignment.Center; }

    void Turn()
    {
        on = !on;
        var from = at;
        Motion.Run(this, 0.35, Motion.Spring, t => { at = from + ((on ? 1 : 0) - from) * t; InvalidateVisual(); });
        Changed?.Invoke(on);
    }

    protected override void OnPointerPressed(PointerPressedEventArgs e) { base.OnPointerPressed(e); Turn(); }
    protected override void OnKeyDown(KeyEventArgs e) { base.OnKeyDown(e); if (e.Key is Key.Space or Key.Enter) { Turn(); e.Handled = true; } }

    public override void Render(DrawingContext c)
    {
        var all = new Rect(Bounds.Size);
        c.DrawRectangle(Paint.White(0.2), null, all, 13, 13);
        using (c.PushOpacity(Math.Clamp(at, 0, 1))) c.DrawRectangle(Paint.Red, null, all, 13, 13);
        if (IsFocused) c.DrawRectangle(null, new Pen(Paint.White(0.5)), all.Deflate(0.5), 13, 13);
        c.DrawEllipse(Brushes.White, null, new Point(13 + 20 * at, 13), 10, 10);
    }
}

/// A row of choices with one picked, and a highlight that slides between them.
sealed class Choices : Border
{
    public Choices((string Name, bool Picked, Action Pick)[] options)
    {
        CornerRadius = new(18); Background = Paint.White(0.08); Padding = new(3); HorizontalAlignment = HorizontalAlignment.Left;
        var highlight = new Border { CornerRadius = new(15), Background = Paint.Paper, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Stretch };
        var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 2 };
        var picked = Math.Max(0, Array.FindIndex(options, o => o.Picked));
        var buttons = new List<(Button Button, TextBlock Text)>();
        Action stop = () => { };
        var sliding = false;
        void Show(bool slide)
        {
            for (var i = 0; i < buttons.Count; i++) buttons[i].Text.Foreground = i == picked ? Brushes.Black : Paint.Bright;
            var to = buttons[picked].Button.Bounds;
            double x = highlight.Margin.Left, w = highlight.Width;
            if (to.Width <= 0) return;
            if (!slide || double.IsNaN(w)) { highlight.Margin = new(to.X, 0, 0, 0); highlight.Width = to.Width; return; }
            stop();
            sliding = true;
            stop = Motion.Run(this, 0.45, Motion.Spring, t => { highlight.Margin = new(Math.Max(0, x + (to.X - x) * t), 0, 0, 0); highlight.Width = Math.Max(1, w + (to.Width - w) * t); }, () => sliding = false);
        }
        for (var i = 0; i < options.Length; i++)
        {
            var (mine, option) = (i, options[i]);
            var text = new TextBlock { Text = option.Name, FontSize = 13, FontWeight = FontWeight.Medium };
            var b = new Plain { Content = new Border { Padding = new(14, 7), Background = Brushes.Transparent, Child = text } };
            AutomationProperties.SetName(b, option.Name);
            b.Click += (_, _) => { if (picked == mine) return; picked = mine; Show(true); option.Pick(); };
            buttons.Add((b, text));
            row.Children.Add(b);
        }
        Child = new Panel { Children = { highlight, row } };
        row.LayoutUpdated += (_, _) =>
        {
            var to = buttons[picked].Button.Bounds;
            if (!sliding && to.Width > 0 && (Math.Abs(highlight.Width - to.Width) > 0.1 || double.IsNaN(highlight.Width) || Math.Abs(highlight.Margin.Left - to.X) > 0.1)) Show(false);
        };
    }
}

/// A button with no look of its own.
class Plain : Button
{
    protected override Type StyleKeyOverride => typeof(ContentControl);
    public Plain() { Focusable = true; Cursor = new(StandardCursorType.Hand); }
}

/// Text drawn from round dots on a 5 by 7 grid.
sealed class DotText : Control
{
    static readonly Dictionary<char, string[]> Shapes = new()
    {
        ['0'] = ["01110", "10001", "10011", "10101", "11001", "10001", "01110"], ['1'] = ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
        ['2'] = ["01110", "10001", "00001", "00110", "01000", "10000", "11111"], ['3'] = ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
        ['4'] = ["00010", "00110", "01010", "10010", "11111", "00010", "00010"], ['5'] = ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
        ['6'] = ["00110", "01000", "10000", "11110", "10001", "10001", "01110"], ['7'] = ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
        ['8'] = ["01110", "10001", "10001", "01110", "10001", "10001", "01110"], ['9'] = ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
        ['h'] = ["10000", "10000", "10110", "11001", "10001", "10001", "10001"], ['e'] = ["00000", "00000", "01110", "10001", "11111", "10000", "01110"],
        ['l'] = ["110", "010", "010", "010", "010", "010", "111"], ['o'] = ["00000", "00000", "01110", "10001", "10001", "10001", "01110"],
        [','] = ["00", "00", "00", "00", "01", "01", "10"],
    };
    static readonly System.Globalization.CultureInfo British = System.Globalization.CultureInfo.GetCultureInfo("en-GB");

    string text = "";
    double dot, gap;
    readonly IBrush color;

    public DotText(double dot, double gap, IBrush? color = null) { this.dot = dot; this.gap = gap; this.color = color ?? Paint.Bright; HorizontalAlignment = HorizontalAlignment.Left; VerticalAlignment = VerticalAlignment.Top; }
    public string Text { get => text; set { if (text == value) return; text = value; AutomationProperties.SetName(this, value); InvalidateMeasure(); InvalidateVisual(); } }
    public double Number { set => Text = Math.Round(value).ToString("N0", British); }
    public void Size(double dot, double gap) { this.dot = dot; this.gap = gap; InvalidateMeasure(); InvalidateVisual(); }

    int Columns => Math.Max(0, text.Where(Shapes.ContainsKey).Sum(c => Shapes[c][0].Length + 1) - 1);
    protected override Size MeasureOverride(Size _) => new(Math.Max(0, Columns * (dot + gap) - gap), 7 * (dot + gap) - gap);

    public override void Render(DrawingContext c)
    {
        double pitch = dot + gap, x = 0, r = dot / 2;
        foreach (var letter in text)
        {
            if (!Shapes.TryGetValue(letter, out var rows)) continue;
            for (var row = 0; row < 7; row++)
                for (var col = 0; col < rows[row].Length; col++)
                    if (rows[row][col] == '1') c.DrawEllipse(color, null, new Point(x + col * pitch + r, row * pitch + r), r, r);
            x += (rows[0].Length + 1) * pitch;
        }
    }
}

/// A sky of dots: a sun or moon by the time of day, with a sound wave rolling along the bottom.
/// The sky is drawn once. Only the strip with the wave, and the dots by the pointer, are ever drawn again.
sealed class DotSky : Panel
{
    const double Pitch = 13, Radius = 3.3;
    static readonly IBrush[] Shades = Enumerable.Range(0, 21).Select(i => Paint.White(i / 20.0)).ToArray();
    static IBrush Shade(double light) => Shades[(int)(Math.Clamp(light, 0, 1) * 20)];

    readonly Still still;
    readonly Wave wave;
    readonly Glow glow = new();
    int? hour;

    public DotSky()
    {
        ClipToBounds = true;
        still = new(this);
        wave = new() { VerticalAlignment = VerticalAlignment.Bottom };
        Children.Add(still);
        Children.Add(wave);
        Children.Add(glow);
        SizeChanged += (_, e) => wave.Height = Math.Min(e.NewSize.Height, Math.Ceiling(Math.Min(74, 14 + e.NewSize.Height * 0.2) / Pitch) * Pitch + e.NewSize.Height % Pitch);
        PointerMoved += (_, e) => glow.At = e.GetPosition(this);
        PointerExited += (_, _) => glow.At = null;
    }

    public int? Hour { set { hour = value; still.InvalidateVisual(); } }
    int Now => hour ?? DateTime.Now.Hour;
    public bool Moving { set => wave.Moving = value; }

    sealed class Still(DotSky sky) : Control
    {
        public override void Render(DrawingContext c)
        {
            var now = sky.Now;
            var colors = Paint.Sky(now);
            double w = Bounds.Width, h = Bounds.Height;
            c.FillRectangle(new LinearGradientBrush { StartPoint = new(0, 0, RelativeUnit.Relative), EndPoint = new(0, 1, RelativeUnit.Relative), GradientStops = { new(colors[0], 0), new(colors[1], 0.55), new(colors[2], 1) } }, new Rect(Bounds.Size));
            var night = now is < 6 or >= 19;
            double sunX = w * 0.83, sunY = h * 0.36, sun = Math.Min(w * 0.16, h * 0.27);
            for (var y = Pitch / 2; y < h; y += Pitch)
                for (var x = Pitch / 2; x < w; x += Pitch)
                {
                    var far = Math.Sqrt((x - sunX) * (x - sunX) + (y - sunY) * (y - sunY));
                    var light = 0.05 + 0.13 * Math.Clamp((x / w - 0.4) * 2, 0, 1);
                    var bite = night ? Math.Sqrt(Math.Pow(x - sunX - sun * 0.5, 2) + Math.Pow(y - sunY + sun * 0.25, 2)) : double.MaxValue;
                    if (far < sun && bite > sun * 0.85) light = 0.95; else if (far < sun * 2) light += 0.2 * (1 - (far - sun) / sun);
                    if (night && y < h * 0.6 && (int)(x * 7 + y * 13) % 97 < 3) light = 0.6; // stars
                    c.DrawEllipse(Shade(light), null, new Point(x, y), Radius, Radius);
                }
        }
    }

    sealed class Wave : Control
    {
        readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromMilliseconds(66) };
        double time;

        public Wave()
        {
            IsHitTestVisible = false;
            ClipToBounds = true;
            timer.Tick += (_, _) => { time += 0.066; InvalidateVisual(); };
            DetachedFromVisualTree += (_, _) => timer.Stop();
        }

        public bool Moving { set { if (value && !Paint.Still) timer.Start(); else timer.Stop(); } }

        public override void Render(DrawingContext c)
        {
            double h = Bounds.Height, tall = (h - 14) / 2;
            for (var x = Pitch / 2; x < Bounds.Width; x += Pitch)
            {
                var top = h - 14 - tall * (1 + Math.Sin(x / 46 + time * 0.9)) * (0.6 + 0.4 * Math.Sin(x / 121 - time * 0.4));
                var brush = Shade(0.42 + 0.2 * Math.Sin(x / 60 - time));
                for (var y = h - Pitch / 2; y > top; y -= Pitch) c.DrawEllipse(brush, null, new Point(x, y), Radius, Radius);
            }
        }
    }

    /// Dots near the pointer light up.
    sealed class Glow : Control
    {
        Point? at;
        public Glow() => IsHitTestVisible = false;
        public Point? At { set { at = value; InvalidateVisual(); } }

        public override void Render(DrawingContext c)
        {
            if (at is not { } p) return;
            const double reach = 85;
            double Snap(double v) => Math.Max(0, Math.Floor((v - reach) / Pitch)) * Pitch + Pitch / 2;
            for (var y = Snap(p.Y); y < Math.Min(Bounds.Height, p.Y + reach); y += Pitch)
                for (var x = Snap(p.X); x < Math.Min(Bounds.Width, p.X + reach); x += Pitch)
                {
                    var near = 1 - Math.Sqrt((x - p.X) * (x - p.X) + (y - p.Y) * (y - p.Y)) / reach;
                    if (near > 0) c.DrawEllipse(Shade(0.75 * near), null, new Point(x, y), Radius, Radius);
                }
        }
    }
}
