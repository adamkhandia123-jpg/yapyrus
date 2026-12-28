using Avalonia;
using Avalonia.Controls;
using Avalonia.Media;
using Avalonia.Media.TextFormatting;

namespace Yapyrus.Ui;

enum Phase { Hidden, Listening, Transcribing, Answering, Pasted, Sent, Message }

/// What the little panel shows while you talk.
sealed class PanelState
{
    public Phase Phase;
    public string Words = "", Message = "";
    public bool IsNote, IsCommand;
    public DateTime Started = DateTime.Now;
    public Func<double> Level = () => 0;
}

/// Draws the panel in whichever look you've picked. Only draws while it's showing.
sealed class PanelView : Control
{
    const int Bars = 34;
    public Look Look;
    public PanelState State = new();
    readonly double[] track = new double[Bars];
    double open, tall, smooth, spin;
    TimeSpan last;
    bool running;
    public event Action? Closed;

    /// Starts drawing, and stops by itself once it has closed.
    public void Wake()
    {
        if (running) return;
        running = true;
        last = default;
        TopLevel.GetTopLevel(this)?.RequestAnimationFrame(Frame);
    }

    /// Everything at its final size, for a picture.
    public void Settle() { open = 1; tall = 1; for (var i = 0; i < Bars; i++) track[i] = 0.15 + 0.75 * Math.Abs(Math.Sin(i * 0.55) * Math.Cos(i * 0.21)); smooth = 0.6; InvalidateVisual(); }

    double tick;
    void Frame(TimeSpan now)
    {
        var step = last == default ? 1 / 60.0 : Math.Min(0.05, (now - last).TotalSeconds);
        last = now;
        double Toward(double value, double goal, double speed) => Paint.Still ? goal : value + (goal - value) * (1 - Math.Exp(-speed * step));
        open = Toward(open, State.Phase == Phase.Hidden ? 0 : 1, State.Phase == Phase.Hidden ? 18 : 14);
        tall = Toward(tall, State.Words.Length > 0 && State.Phase is Phase.Listening or Phase.Answering or Phase.Transcribing && State.Words.Length > 0 ? 1 : 0, 13);
        var level = State.Phase is Phase.Listening or Phase.Answering ? State.Level() : 0;
        smooth = Toward(smooth, level, level > smooth ? 26 : 9);
        spin += step;
        for (tick += step; tick > 0.045; tick -= 0.045) { Array.Copy(track, 1, track, 0, Bars - 1); track[^1] = smooth; }
        InvalidateVisual();
        if (State.Phase == Phase.Hidden && open < 0.01)
        {
            open = tall = 0; running = false; Array.Clear(track);
            Closed?.Invoke();
            return;
        }
        TopLevel.GetTopLevel(this)?.RequestAnimationFrame(Frame);
    }

    static readonly Typeface Face = new(Paint.Font), Strong = new(Paint.Font, weight: FontWeight.Medium);
    static TextLayout Line(string text, double size, IBrush color, double width = double.PositiveInfinity, bool strong = false, TextWrapping wrap = TextWrapping.NoWrap) =>
        new(text, strong ? Strong : Face, size, color, TextAlignment.Left, wrap, wrap == TextWrapping.NoWrap ? TextTrimming.CharacterEllipsis : TextTrimming.None, maxWidth: width, lineHeight: size * 1.38);

    /// The newest three lines.
    static TextLayout Newest(string text, double size, double width)
    {
        var words = text.Split(' ');
        for (var from = 0; ; from += 4)
        {
            var t = Line(string.Join(' ', words[Math.Min(from, words.Length - 1)..]), size, Paint.Bright, width, wrap: TextWrapping.Wrap);
            if (t.TextLines.Count <= 3 || from + 4 >= words.Length) return t;
        }
    }

    string Status => State.Phase switch
    {
        Phase.Message => State.Message, Phase.Pasted => State.IsNote ? "Saved" : State.IsCommand ? "Done" : "Pasted", Phase.Sent => "Sent",
        Phase.Transcribing => State.IsCommand ? "Working on it" : "Finishing", _ => "",
    };

    IBrush Mark => State.Phase is Phase.Pasted or Phase.Sent ? Brushes.White : Paint.Red;

    public override void Render(DrawingContext c)
    {
        if (open <= 0.001) return;
        switch (Look)
        {
            case Look.Orb: Orb(c); break;
            case Look.Edge: Edge(c); break;
            default: Capsule(c); break;
        }
    }

    void Capsule(DrawingContext c)
    {
        double w = Bounds.Width, h = Bounds.Height, scale = 0.7 + 0.3 * open;
        var words = tall > 0.02 && State.Words.Length > 0 ? Newest(State.Words, 15, 384) : null;
        var extra = words is null ? 0 : (words.Height + 12) * tall;
        double width = (State.Phase == Phase.Message ? Math.Max(200, Line(State.Message, 13, Paint.Bright, strong: true).Width + 66) : words is null && tall < 0.02 ? 236 : 236 + 188 * tall) * scale;
        double height = (44 + extra) * scale;
        var fromTop = Look != Look.Bottom;
        var box = new Rect((w - width) / 2, fromTop ? 14 * open : h - height - 14 * open, width, height);
        using (c.PushOpacity(Math.Min(1, open * 1.4)))
        {
            c.DrawRectangle(Brushes.Black, new Pen(Paint.White(0.14)), box, 22, 22, new BoxShadows(new BoxShadow { Blur = 22, OffsetY = 7, Color = Color.FromArgb(110, 0, 0, 0) }));
            using var clip = c.PushClip(new RoundedRect(box, 22));
            Top(c, box.X + 20, box.Y + 22 * scale, box.Width - 40);
            if (words is not null) using (c.PushOpacity(tall)) words.Draw(c, new Point(box.X + 20, box.Y + 44));
        }
    }

    /// The dot, the moving bars and the time, or a short message.
    void Top(DrawingContext c, double x, double y, double width)
    {
        var beat = State.Phase == Phase.Transcribing ? 0.6 + 0.4 * Math.Abs(Math.Sin(spin * 4)) : 1;
        using (c.PushOpacity(beat)) c.DrawEllipse(Mark, null, new Point(x + 4, y), 4.5, 4.5);
        if (Status is { Length: > 0 } status)
        {
            var t = Line(status, 13, Paint.Bright, Math.Max(10, width - 20), strong: true);
            t.Draw(c, new Point(x + 20, y - t.Height / 2));
            return;
        }
        var label = State.IsNote ? "Note" : State.IsCommand ? "Command" : $"{(int)(DateTime.Now - State.Started).TotalMinutes}:{(DateTime.Now - State.Started).Seconds:00}";
        var time = Line(State.Phase == Phase.Answering ? "" : label, 12, Paint.Quiet);
        double right = State.Phase == Phase.Answering ? 0 : Math.Max(30, time.Width) + 12, room = width - 20 - right;
        if (right > 0) time.Draw(c, new Point(x + width - time.Width, y - time.Height / 2));
        var shown = Math.Min(Bars, (int)(room / 5.6));
        var pitch = room / Math.Max(1, shown);
        for (var i = 0; i < shown; i++)
        {
            var tallness = 3 + 21 * track[Bars - shown + i];
            c.DrawRectangle(Brushes.White, null, new Rect(x + 20 + i * pitch, y - tallness / 2, 3, tallness), 1.5, 1.5);
        }
    }

    void Orb(DrawingContext c)
    {
        double r = 27 * open, x = Bounds.Width - 44, y = Bounds.Height - 44;
        if (State.Phase is Phase.Listening or Phase.Answering) c.DrawEllipse(null, new Pen(Paint.Red, 3), new Point(x, y), r + 3 + 11 * smooth, r + 3 + 11 * smooth);
        c.DrawEllipse(Brushes.Black, new Pen(Paint.White(0.2)), new Point(x, y), r, r);
        for (var i = 0; i < 5; i++)
        {
            var t = State.Phase == Phase.Transcribing ? 6 + 9 * Math.Abs(Math.Sin(spin * 5 + i * 0.7)) : 5 + 22 * track[Bars - 5 + i];
            c.DrawRectangle(State.Phase is Phase.Pasted or Phase.Sent ? Paint.Red : Brushes.White, null, new Rect(x - 13 + i * 5.6, y - t * open / 2, 3.4, t * open), 1.7, 1.7);
        }
        var text = Status.Length > 0 ? Line(Status, 13, Paint.Bright, 300, true) : tall > 0.02 ? Newest(State.Words, 14, 300) : null;
        if (text is null) return;
        var width = text.Width + 32;
        var box = new Rect(x - 46 - width, y + 24 - text.Height - 20, width, text.Height + 20);
        using (c.PushOpacity(open))
        {
            c.DrawRectangle(Brushes.Black, new Pen(Paint.White(0.14)), box, 20, 20);
            text.Draw(c, new Point(box.X + 16, box.Y + 10));
        }
    }

    void Edge(DrawingContext c)
    {
        var all = new Rect(Bounds.Size);
        using (c.PushOpacity(open))
        {
            var glow = 5 + 9 * smooth;
            for (var i = 3; i >= 0; i--) using (c.PushOpacity(i == 0 ? 1 : 0.16)) c.DrawRectangle(null, new Pen(Paint.Red, glow * (1 + i * 0.7)), all.Deflate(glow / 2), 8, 8);
            var text = Status.Length > 0 ? Line(Status, 14, Paint.Bright, 420, true) : tall > 0.02 ? Newest(State.Words, 16, 520) : null;
            if (text is null) return;
            var box = new Rect((all.Width - text.Width) / 2 - 20, all.Height - 74 - text.Height, text.Width + 40, text.Height + 24);
            c.DrawRectangle(Brushes.Black, new Pen(Paint.White(0.14)), box, 22, 22);
            text.Draw(c, new Point(box.X + 20, box.Y + 12));
        }
    }
}

/// The see-through window the panel is drawn in. Clicks go through it, and it never takes the keyboard.
sealed class PanelWindow : Window
{
    readonly PanelView view = new();
    public PanelState State => view.State;

    public PanelWindow()
    {
        WindowDecorations = WindowDecorations.None;
        TransparencyLevelHint = [WindowTransparencyLevel.Transparent];
        Background = Brushes.Transparent;
        ShowInTaskbar = ShowActivated = CanResize = false;
        Topmost = true;
        Focusable = IsHitTestVisible = false;
        Title = "Yapyrus panel";
        Content = view;
        view.Closed += Hide;
    }

    public void Present()
    {
        var look = Settings.Current.Look;
        var monitor = Win32.DisplayInUse();
        var caret = look == Look.Cursor ? Win32.Caret() : null;
        if (look == Look.Cursor && caret is null) look = Look.Pill; // this app doesn't share where the cursor is
        if (caret is { } known) monitor = known.Monitor;
        var (work, all, scale) = Win32.Display(monitor);
        var size = look == Look.Edge ? new Size(all.Width / scale, all.Height / scale) : new Size(480, 170);
        double w = size.Width * scale, h = size.Height * scale;
        var (x, y) = look switch
        {
            Look.Edge => (all.X, all.Y),
            Look.Bottom => (work.X + (work.Width - w) / 2, work.Bottom - h),
            Look.Orb => (work.Right - w, work.Bottom - h),
            Look.Cursor => (Math.Clamp(caret!.Value.Caret.X - w / 2, work.X, work.Right - w), Math.Min(caret.Value.Caret.Bottom, work.Bottom - h)),
            _ => (work.X + (work.Width - w) / 2, work.Y),
        };
        view.Look = look;
        Position = new((int)x, (int)y);
        Width = size.Width; Height = size.Height;
        if (!IsVisible)
        {
            Show();
            if (TryGetPlatformHandle()?.Handle is { } handle) Win32.MakeGhost(handle);
            Position = new((int)x, (int)y); // again, because moving to a display with another scale can shift it
        }
        view.Wake();
    }
}
