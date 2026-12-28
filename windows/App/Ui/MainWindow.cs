using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Controls.Primitives;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Platform;
using Avalonia.Threading;

namespace Yapyrus.Ui;

/// How much room a page has, so it can fill a big window instead of floating in the middle.
readonly record struct Room(double Width, double Height)
{
    public double Scale => Math.Round(Math.Clamp(Math.Min((Width - 48) / 912, (Height - 120) / 760), 1, 1.8), 2);
    public bool IsWide => Width >= 1240;
}

/// One page. It's put together again when the room it has changes, or what it shows does.
abstract class PageView : ScrollViewer
{
    protected readonly Brain Brain;
    protected Room Room { get; private set; } = new(960, 800);
    readonly Border holder = new() { Padding = new(24, 32, 24, 104), MaxWidth = 1840 };

    protected PageView(Brain brain)
    {
        Brain = brain;
        VerticalScrollBarVisibility = ScrollBarVisibility.Hidden;
        HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled;
        Content = holder;
    }

    protected override Type StyleKeyOverride => typeof(ScrollViewer);
    protected abstract Control Build();
    public virtual bool Showing { set { } }

    public void Fit(Size size)
    {
        var room = new Room(size.Width, size.Height);
        if (holder.Child is not null && room == Room) return;
        Room = room;
        Rebuild();
    }

    protected void Rebuild() => holder.Child = Build();
}

sealed class MainWindow : Window
{
    readonly Brain brain;
    readonly PageView[] pages;
    readonly Dock dock;
    readonly Panel stage = new() { ClipToBounds = true };
    Welcome? welcome;
    Action stop = () => { };
    double position;

    public MainWindow(Brain brain)
    {
        this.brain = brain;
        Title = "Yapyrus";
        Width = 980; Height = 840; MinWidth = 720; MinHeight = 480;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Background = Paint.Ink;
        FontFamily = Paint.Font;
        Icon = new WindowIcon(AssetLoader.Open(new Uri("avares://Yapyrus/Assets/Yapyrus.ico")));
        pages = [new HomePage(brain), new NotesPage(brain), new WordsPage(brain), new FilesPage(brain), new PrivacyPage(brain), new SettingsPage(brain, () => ShowWelcome(true))];
        foreach (var page in pages) { page.RenderTransform = new TranslateTransform(); stage.Children.Add(page); }
        var fade = new Border
        {
            Height = 110, VerticalAlignment = VerticalAlignment.Bottom, IsHitTestVisible = false,
            Background = new LinearGradientBrush { StartPoint = new(0, 0, RelativeUnit.Relative), EndPoint = new(0, 1, RelativeUnit.Relative), GradientStops = { new(Color.FromArgb(0, 9, 9, 9), 0), new(Color.FromRgb(9, 9, 9), 1) } },
        };
        dock = new Dock(p => { stop(); position = p; Arrange(); }, page => Go(page, true)) { VerticalAlignment = VerticalAlignment.Bottom, HorizontalAlignment = HorizontalAlignment.Center, Margin = new(0, 0, 0, 20) };
        Content = new Panel { Children = { stage, fade, dock } };
        stage.SizeChanged += (_, _) => { foreach (var page in pages) page.Fit(stage.Bounds.Size); Arrange(); };
        Activated += (_, _) => { brain.Refresh(); Rest(false); };
        Deactivated += (_, _) => Rest(true);
        // Closing the window leaves Yapyrus listening for its key, by the clock.
        Closing += (_, e) => { if (e.CloseReason != WindowCloseReason.WindowClosing) return; e.Cancel = true; Rest(true); Hide(); };
        KeyDown += (_, e) => { if (e.KeyModifiers == KeyModifiers.Control && e.Key is >= Key.D1 and <= Key.D6) Go((Page)(e.Key - Key.D1), true); };
        if (!Settings.Current.Welcomed) ShowWelcome(false);
    }

    public PageView PageOf(Page page) => pages[(int)page];

    public void Open(Page page)
    {
        var hidden = !IsVisible;
        Go(page, !hidden);
        if (!placed) { placed = true; FitScreen(); }
        Show();
        if (WindowState == WindowState.Minimized) WindowState = WindowState.Normal;
        Activate();
        if (hidden) ((HomePage)pages[0]).Sweep();
    }

    bool placed;

    /// The whole window, with its title bar, has to fit on a small laptop too.
    void FitScreen()
    {
        if ((Screens.ScreenFromWindow(this) ?? Screens.Primary) is not { } screen) return;
        double wide = screen.WorkingArea.Width / screen.Scaling, tall = screen.WorkingArea.Height / screen.Scaling;
        (Width, Height) = Fitted(wide, tall);
        WindowStartupLocation = WindowStartupLocation.Manual;
        Position = new(screen.WorkingArea.X + (int)((wide - Width) / 2 * screen.Scaling), screen.WorkingArea.Y + (int)(Math.Max(0, tall - Height - TitleBar) / 2 * screen.Scaling));
    }

    const double TitleBar = 32;
    public static (double Width, double Height) Fitted(double wide, double tall) => (Math.Clamp(wide - 24, 720, 980), Math.Clamp(tall - TitleBar - 16, 480, 840));

    /// Nothing moves while you're looking at something else, so it costs nothing.
    void Rest(bool resting) { for (var i = 0; i < pages.Length; i++) pages[i].Showing = !resting && welcome is null && Math.Abs(position - i) < 0.5; }

    public void Go(Page page, bool slide)
    {
        stop();
        double from = position, to = (int)page;
        void At(double t) { position = from + (to - from) * t; Arrange(); }
        if (slide && IsVisible) stop = Motion.Run(this, 0.55, Motion.Spring, At, () => Rest(false)); else At(1);
        Rest(false);
    }

    void Arrange()
    {
        dock.Position = position;
        for (var i = 0; i < pages.Length; i++)
        {
            var away = i - position;
            pages[i].IsVisible = Math.Abs(away) < 0.999;
            pages[i].Opacity = 1 - 0.75 * Math.Min(1, Math.Abs(away));
            ((TranslateTransform)pages[i].RenderTransform!).X = away * stage.Bounds.Width;
        }
    }

    void ShowWelcome(bool again)
    {
        if (welcome is not null) return;
        var all = (Panel)Content!;
        welcome = new Welcome(brain, again, () =>
        {
            Settings.Current.Welcomed = true;
            Settings.Current.Save();
            all.Children.Remove(welcome!);
            welcome = null;
            Go(Page.Home, false);
            ((HomePage)pages[0]).Sweep();
        });
        all.Children.Add(welcome);
        Rest(true);
    }
}

/// The floating tab bar. Drag the highlight and the pages follow.
sealed class Dock : Border
{
    const double Wide = 88, Tall = 46;
    static readonly int Last = Enum.GetValues<Page>().Length - 1;
    readonly Border thumb = new() { Width = Wide, Height = Tall, CornerRadius = new(23), Background = Paint.White(0.2), BorderBrush = Paint.White(0.16), BorderThickness = new(1), HorizontalAlignment = HorizontalAlignment.Left, RenderTransformOrigin = RelativePoint.Center };
    readonly List<Control> items = [];
    readonly Action<double> drag;
    readonly Action<Page> select;
    double position, dragFrom, dragAt;
    bool pressed, dragging;

    static readonly string[] Icons =
    [
        "M1,1H7V7H1Z M10,1H16V7H10Z M1,10H7V16H1Z M10,10H16V16H10Z", // four tiles
        "M2,1.5H15V11L10.5,15.5H2Z M15,11H10.5V15.5 M5,5.5H12 M5,8.5H9.5", // a note
        "M3,1.5H14V15.5H4.5A1.5,1.5 0 0 1 3,14Z M3,13.5H14 M6,5H11", // a book
        "M2,7V10 M5,4.5V12.5 M8,2V15 M11,5V12 M14,7V10", // sound
        "M3,7.5H14V15.5H3Z M5.5,7.5V5A3,3 0 0 1 11.5,5V7.5", // a lock
        "M1.5,4H15.5 M1.5,8.5H15.5 M1.5,13H15.5 M5,2.5V5.5 M11,7V10 M7,11.5V14.5", // sliders
    ];

    public Dock(Action<double> drag, Action<Page> select)
    {
        (this.drag, this.select) = (drag, select);
        Padding = new(5); CornerRadius = new(28); Cursor = new(StandardCursorType.Hand);
        Background = new SolidColorBrush(Color.FromArgb(240, 33, 33, 33)); BorderBrush = Paint.White(0.12); BorderThickness = new(1);
        BoxShadow = new BoxShadows(new BoxShadow { Blur = 24, OffsetY = 10, Color = Color.FromArgb(130, 0, 0, 0) });
        var row = new StackPanel { Orientation = Orientation.Horizontal };
        foreach (var page in Enum.GetValues<Page>())
        {
            var icon = new Avalonia.Controls.Shapes.Path { Data = Geometry.Parse(Icons[(int)page]), Stroke = Brushes.White, StrokeThickness = 1.5, StrokeLineCap = PenLineCap.Round, StrokeJoin = PenLineJoin.Round, Width = 17, Height = 17, HorizontalAlignment = HorizontalAlignment.Center };
            var name = new TextBlock { Text = page.ToString(), FontSize = 10, FontWeight = FontWeight.Medium, Foreground = Brushes.White, HorizontalAlignment = HorizontalAlignment.Center };
            var item = new Plain { Width = Wide, Height = Tall, IsHitTestVisible = false, Content = new StackPanel { Spacing = 3, VerticalAlignment = VerticalAlignment.Center, Children = { icon, name } } };
            item.Click += (_, _) => select(page);
            AutomationProperties.SetName(item, page.ToString());
            items.Add(item);
            row.Children.Add(item);
        }
        Child = new Panel { Children = { thumb, row } };
        Position = 0;
    }

    public double Position
    {
        set
        {
            position = value;
            thumb.Margin = new(0);
            thumb.RenderTransform = dragging ? new MatrixTransform(Matrix.CreateScale(1.06, 1.1) * Matrix.CreateTranslation(value * Wide, 0)) : new TranslateTransform(value * Wide, 0);
            for (var i = 0; i < items.Count; i++) items[i].Opacity = 0.62 + 0.38 * Math.Max(0, 1 - Math.Abs(value - i));
        }
    }

    /// Past either end it follows less and less, like a rubber band.
    public static double Stretch(double wanted) =>
        wanted < 0 ? -0.28 * (1 - 1 / (1 - wanted)) : wanted > Last ? Last + 0.28 * (1 - 1 / (1 + wanted - Last)) : wanted;

    protected override void OnPointerPressed(PointerPressedEventArgs e)
    {
        base.OnPointerPressed(e);
        pressed = true;
        dragAt = e.GetPosition(this).X;
        dragFrom = position;
        e.Pointer.Capture(this);
    }

    protected override void OnPointerMoved(PointerEventArgs e)
    {
        base.OnPointerMoved(e);
        var moved = e.GetPosition(this).X - dragAt;
        if (!pressed || (!dragging && Math.Abs(moved) < 4)) return;
        dragging = true;
        drag(Stretch(dragFrom + moved / Wide));
    }

    protected override void OnPointerReleased(PointerReleasedEventArgs e)
    {
        base.OnPointerReleased(e);
        if (!pressed) return;
        var landing = dragging ? position : (e.GetPosition(this).X - 5) / Wide - 0.5;
        pressed = dragging = false;
        e.Pointer.Capture(null);
        select((Page)Math.Clamp((int)Math.Round(landing), 0, Last));
    }
}
