using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;

namespace Yapyrus.Ui;

/// First run: say hello, check the microphone, and try it for real.
sealed class Welcome : Panel
{
    enum Step { Hello, Microphone, Try, Done }
    readonly Brain brain;
    readonly Action finish;
    readonly DotSky sky = new();
    readonly Panel page = new() { VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Left };
    readonly StackPanel progress = new() { Orientation = Orientation.Horizontal, Spacing = 7, VerticalAlignment = VerticalAlignment.Top };
    readonly DockPanel buttons = new() { VerticalAlignment = VerticalAlignment.Bottom, LastChildFill = false };
    readonly Recorder recorder = new() { Keep = false };
    Step step;
    bool atLogin = true, microphone, tried;

    public Welcome(Brain brain, bool again, Action finish)
    {
        (this.brain, this.finish) = (brain, finish);
        if (again) atLogin = OperatingSystem.IsWindows() && Desktop.OpensAtLogin;
        var shade = new Border { Background = new LinearGradientBrush { StartPoint = new(0, 0, RelativeUnit.Relative), EndPoint = new(1, 0, RelativeUnit.Relative), GradientStops = { new(Color.FromArgb(140, 0, 0, 0), 0), new(Color.FromArgb(30, 0, 0, 0), 1) } } };
        Children.Add(sky);
        Children.Add(shade);
        Children.Add(new Panel { Margin = new(56, 48, 56, 40), Children = { progress, page, buttons } });
        AttachedToVisualTree += (_, _) => { sky.Moving = true; Show(false); };
        DetachedFromVisualTree += (_, _) => { sky.Moving = false; recorder.Stop(); };
    }

    public int StepNumber { set { step = (Step)value; Show(false); } }

    void Go(int by) { step = (Step)Math.Clamp((int)step + by, 0, (int)Step.Done); Show(true); }

    static StackPanel Words(string title, string detail)
    {
        var t = Make.Text(title, 46, null, FontWeight.Light);
        var d = Make.Text(detail, 17, Paint.White(0.92));
        d.LineHeight = 26;
        return new StackPanel { Spacing = 12, MaxWidth = 580, HorizontalAlignment = HorizontalAlignment.Left, Children = { t, d } };
    }

    static Pill Big(string text, Action act)
    {
        var b = Make.Button(text, act, strong: true);
        var face = (Border)b.Content!;
        face.Padding = new(24, 13);
        face.CornerRadius = new(24);
        ((TextBlock)face.Child!).FontSize = 16;
        return b;
    }

    void Show(bool slide)
    {
        if (step != Step.Microphone) recorder.Stop();
        progress.Children.Clear();
        foreach (var s in Enum.GetValues<Step>()) progress.Children.Add(new Border { Width = s == step ? 30 : 8, Height = 8, CornerRadius = new(4), Background = s == step ? Paint.Red : Paint.White(s < step ? 1 : 0.35) });
        page.Children.Clear();
        page.Children.Add(step switch
        {
            Step.Hello => Hello(), Step.Microphone => Microphone(), Step.Try => Try(), _ => Finished(),
        });
        Bottom();
        if (!slide) return;
        var move = new TranslateTransform(70, 0);
        page.RenderTransform = move;
        Motion.Run(this, 0.5, Motion.Ease, t => { move.X = 70 * (1 - t); page.Opacity = t; });
    }

    void Bottom()
    {
        buttons.Children.Clear();
        if (step != Step.Hello) { var back = Make.Button("Back", () => Go(-1)); back.OverPicture = true; DockPanel.SetDock(back, Avalonia.Controls.Dock.Left); back.VerticalAlignment = VerticalAlignment.Center; buttons.Children.Add(back); }
        var waiting = step == Step.Microphone && !microphone || step == Step.Try && !tried;
        var next = step == Step.Done
            ? Big("Start using Yapyrus", () => { if (atLogin != Desktop.OpensAtLogin) Desktop.OpensAtLogin = atLogin; finish(); })
            : waiting ? new Func<Pill>(() => { var skip = Make.Button("Skip for now", () => Go(1)); skip.OverPicture = true; return skip; })() : Big(step == Step.Hello ? "Get started" : "Continue", () => Go(1));
        DockPanel.SetDock(next, Avalonia.Controls.Dock.Right);
        next.VerticalAlignment = VerticalAlignment.Center;
        buttons.Children.Add(next);
    }

    Control Hello()
    {
        var hello = new DotText(13, 4.4) { Text = "hello" };
        return new StackPanel { Spacing = 26, Children = { hello, Words("Talk, and your PC types.", "It works offline, and nothing you say ever leaves this PC. It takes a minute to set up.") } };
    }

    Control Microphone()
    {
        var bars = new Bars(() => recorder.Level) { Width = 420, Height = 64 };
        var all = new StackPanel { Spacing = 26, Children = { Words("First, let’s hear you", "Say something and watch it move. Yapyrus listens only while you’re dictating, and the sound is never saved.") } };
        var box = new Border { Background = new SolidColorBrush(Color.FromArgb(150, 0, 0, 0)), CornerRadius = new(26), Padding = new(18), HorizontalAlignment = HorizontalAlignment.Left, Child = bars };
        all.Children.Add(box);
        Start();
        return all;

        async void Start()
        {
            try { await Task.Run(recorder.Start); microphone = true; }
            catch (Exception)
            {
                microphone = false;
                all.Children.Remove(box);
                var why = Make.Text("Windows isn’t letting Yapyrus use a microphone. Turn on “Let desktop apps access your microphone”, then try again.", 15);
                why.MaxWidth = 460;
                why.HorizontalAlignment = HorizontalAlignment.Left;
                var again = Make.Button("Try again", () => Show(false));
                again.OverPicture = true;
                all.Children.Add(Make.Column(14, why, Make.Row(10, Big("Open microphone settings", Brain.OpenMicrophoneSettings), again)));
            }
            if (step == Step.Microphone) Bottom(); else recorder.Stop();
        }
    }

    Control Try()
    {
        var key = SettingsPage.NameOf(Settings.Current.Key);
        var box = new TextBox { PlaceholderText = "Your words will land here", PlaceholderForeground = new SolidColorBrush(Color.FromArgb(130, 0, 0, 0)), FontSize = 20, Foreground = Brushes.Black, CaretBrush = Brushes.Black, Background = Paint.Paper, BorderThickness = new(0), CornerRadius = new(26), Padding = new(20), Width = 520, Height = 120, TextWrapping = TextWrapping.Wrap, HorizontalAlignment = HorizontalAlignment.Left, VerticalContentAlignment = VerticalAlignment.Top };
        box.PropertyChanged += (_, e) => { if (e.Property == TextBox.TextProperty && !tried && box.Text?.Length > 0) { tried = true; Bottom(); } };
        Dispatcher.UIThread.Post(() => box.Focus(), DispatcherPriority.Background);
        return new StackPanel { Spacing = 24, Children = { Words("Now you try", $"Tap {key}, say “Hello there”, then tap it again."), new StackPanel { Orientation = Orientation.Horizontal, Spacing = 22, Children = { box, new KeyCap(key.Split(' ')[1]) } } } };
    }

    Control Finished()
    {
        static Control Tip(string key, string what) => Make.Row(12, new Border { Background = new SolidColorBrush(Color.FromArgb(150, 0, 0, 0)), CornerRadius = new(10), Padding = new(12, 7), Child = Make.Medium(key) }, Make.Text(what, 16));
        var login = Make.Switch("Open Yapyrus when I sign in", "It waits quietly by the clock until you tap the key.", atLogin, on => atLogin = on);
        login.Width = 460;
        login.HorizontalAlignment = HorizontalAlignment.Left;
        return new StackPanel { Spacing = 26, Children = { Words("You’re all set", $"Tap {SettingsPage.NameOf(Settings.Current.Key)} in any app and start talking."), Make.Column(14, Tip("Enter", "sends what you said"), Tip("The same key", "pastes it without sending"), Tip("That key twice", "saves a note"), Tip("“Papyrus, open Edge”", "gives a command")), login } };
    }
}

/// Moving bars that follow a sound.
sealed class Bars : Control
{
    readonly double[] track = new double[48];
    readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromMilliseconds(33) };
    public Bars(Func<double> level)
    {
        timer.Tick += (_, _) => { Array.Copy(track, 1, track, 0, 47); track[47] += (level() - track[47]) * 0.55; InvalidateVisual(); };
        AttachedToVisualTree += (_, _) => timer.Start();
        DetachedFromVisualTree += (_, _) => timer.Stop();
    }
    public override void Render(DrawingContext c)
    {
        var pitch = Bounds.Width / 48;
        for (var i = 0; i < 48; i++) { var h = 4 + (Bounds.Height - 4) * track[i]; c.DrawRectangle(Brushes.White, null, new Rect(i * pitch, (Bounds.Height - h) / 2, 4, h), 2, 2); }
    }
}

/// A key that keeps pressing itself, to show what to do.
sealed class KeyCap : Border
{
    public KeyCap(string name)
    {
        Width = 84; Height = 76; CornerRadius = new(16); Background = new SolidColorBrush(Color.FromRgb(26, 26, 26)); BorderBrush = Paint.White(0.2); BorderThickness = new(1); Padding = new(11);
        RenderTransformOrigin = RelativePoint.Center; VerticalAlignment = VerticalAlignment.Center;
        Child = new TextBlock { Text = name, FontSize = 16, FontWeight = FontWeight.Medium, Foreground = Brushes.White, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom };
        var timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1.7) };
        timer.Tick += async (_, _) =>
        {
            Background = Paint.Red; RenderTransform = new ScaleTransform(0.9, 0.9);
            await Task.Delay(180);
            Background = new SolidColorBrush(Color.FromRgb(26, 26, 26)); RenderTransform = null;
        };
        AttachedToVisualTree += (_, _) => { if (!Paint.Still) timer.Start(); };
        DetachedFromVisualTree += (_, _) => timer.Stop();
    }
}
