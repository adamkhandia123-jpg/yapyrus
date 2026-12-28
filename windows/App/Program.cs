using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Platform;
using Avalonia.Styling;
using Avalonia.Themes.Simple;
using Avalonia.Threading;
using Yapyrus.Ui;

namespace Yapyrus;

static class Program
{
    [STAThread]
    static int Main(string[] arguments)
    {
        if (arguments is ["--transcribe", .. var files]) return Transcribe(files).GetAwaiter().GetResult();

        // A second copy would hear the key too, and paste everything twice. It just asks the first to show itself.
        using var only = new Mutex(true, "Yapyrus.Only", out var first);
        using var knock = new EventWaitHandle(false, EventResetMode.AutoReset, "Yapyrus.Show");
        if (!first) { knock.Set(); return 0; }
        ThreadPool.RegisterWaitForSingleObject(knock, (_, _) => Dispatcher.UIThread.Post(() => App.Brain.Show(Page.Home)), null, -1, false);

        Settings.Read();
        App.Quiet = arguments.Contains("--quiet");
        return Build().StartWithClassicDesktopLifetime(arguments, ShutdownMode.OnExplicitShutdown);
    }

    public static AppBuilder Build() => AppBuilder.Configure<App>().UsePlatformDetect().WithInterFont();

    /// Prints the text of each recording, to check the speech model without a microphone.
    static async Task<int> Transcribe(string[] files)
    {
        Win32.AttachConsole(-1);
        try
        {
            using var speech = new Transcriber(Transcriber.Folder);
            await speech.Prepare();
            foreach (var file in files)
            {
                var clock = System.Diagnostics.Stopwatch.StartNew();
                var text = await new RollingText(speech.Transcribe).Read(Recorder.FromFile(file, default), last: true);
                Console.WriteLine($"{clock.Elapsed.TotalSeconds:0.00}s | {text}");
            }
            return 0;
        }
        catch (Exception e) { Console.WriteLine($"failed: {e.Message}"); return 1; }
    }
}

sealed class App : Application
{
    public static readonly Brain Brain = new();
    public static bool Quiet;
    MainWindow? window;

    public override void Initialize()
    {
        RequestedThemeVariant = ThemeVariant.Dark;
        Styles.Add(new SimpleTheme());
    }

    public override void OnFrameworkInitializationCompleted()
    {
        if (ApplicationLifetime is IClassicDesktopStyleApplicationLifetime life)
        {
            Brain.Show = page => { window ??= new(Brain); window.Open(page); };
            Brain.Start();
            AddTray(life);
            if (!Quiet || !Settings.Current.Welcomed) Brain.Show(Page.Home);
        }
        base.OnFrameworkInitializationCompleted();
    }

    /// The icon by the clock, which is where Yapyrus lives when its window is closed.
    void AddTray(IClassicDesktopStyleApplicationLifetime life)
    {
        static NativeMenuItem Item(string name, Action act)
        {
            var item = new NativeMenuItem(name);
            item.Click += (_, _) => act();
            return item;
        }
        var menu = new NativeMenu();
        menu.Items.Add(Item("Open Yapyrus", () => Brain.Show(Page.Home)));
        menu.Items.Add(Item("Open notes", () => Brain.Show(Page.Notes)));
        menu.Items.Add(Item("Copy last dictation", () => { if (Brain.History.Entries.FirstOrDefault() is { } last) _ = Paster.Copy(last.Text); }));
        menu.Items.Add(new NativeMenuItemSeparator());
        menu.Items.Add(Item("Report a problem", () => Desktop.Browse(Brain.Site + "/issues/new/choose")));
        menu.Items.Add(Item("Quit Yapyrus", () => { Brain.Keyboard.Dispose(); life.Shutdown(); }));
        var icon = new TrayIcon
        {
            Icon = new WindowIcon(AssetLoader.Open(new Uri("avares://Yapyrus/Assets/Yapyrus.ico"))),
            ToolTipText = "Yapyrus",
            Menu = menu,
        };
        icon.Clicked += (_, _) => Brain.Show(Page.Home);
        TrayIcon.SetIcons(this, [icon]);
    }
}
