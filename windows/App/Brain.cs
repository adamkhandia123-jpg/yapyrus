using Avalonia.Threading;
using Microsoft.Win32;

namespace Yapyrus;

enum Page { Home, Notes, Words, Files, Privacy, Settings }

/// Holds the parts together.
sealed class Brain
{
    public const string Site = "https://github.com/adamkhandia123-jpg/yapyrus";

    public readonly Keyboard Keyboard = new();
    public readonly Transcriber Speech = new(Transcriber.Folder);
    /// Looks for LM Studio or Ollama. Pictures leave this out.
    public bool LooksForModels = true;
    public readonly History History = new();
    public readonly Notes Notes = new();
    public readonly Words Words = new();
    public readonly IMicrophone Microphone;
    public readonly Dictation Dictation;
    public Summary Summary { get; set; } = new();
    public bool ModelFailed { get; private set; }
    public Action<Page> Show = _ => { };
    public event Action? Refreshed;
    public event Action<KeyAction>? KeyPressed;

    readonly Recorder ears = new() { Keep = false };
    ClapDetector claps = new();
    SpeechCutter cutter = new();
    bool locked;

    public Brain(IMicrophone? microphone = null)
    {
        Microphone = microphone ?? new Recorder();
        Dictation = new(this);
    }

    public void Start()
    {
        Keyboard.Pressed += action => Dispatcher.UIThread.Post(() => { KeyPressed?.Invoke(action); Dictation.Handle(action); }, DispatcherPriority.Send);
        Keyboard.Start();
        ears.Heard = Listen;
        SystemEvents.SessionSwitch += (_, e) => Dispatcher.UIThread.Post(() =>
        {
            if (e.Reason == SessionSwitchReason.SessionLock) locked = true;
            if (e.Reason == SessionSwitchReason.SessionUnlock) locked = false;
            ListenToWake();
        });
        var tidy = new DispatcherTimer { Interval = TimeSpan.FromSeconds(20) };
        tidy.Tick += (_, _) => History.DeleteExpired();
        History.Changed += () => tidy.IsEnabled = History.Entries.Count > 0;
        Refresh();
        ListenToWake();
        Desktop.WarmUp();
        _ = Prepare();
    }

    async Task Prepare()
    {
        try { await Speech.Prepare(); } catch (Exception) { ModelFailed = true; Refreshed?.Invoke(); }
    }

    public async void Refresh()
    {
        Summary = await Task.Run(() => new Summary(StatsLog.Read(), DateTime.Today));
        Refreshed?.Invoke();
    }

    /// Off unless it's been switched on, and never while dictating or locked.
    public void ListenToWake()
    {
        var wanted = Dictation?.Mode == Mode.Idle && !locked && (Settings.Current.Claps || Settings.Current.WakeWords);
        if (wanted == ears.IsOn) return;
        if (!wanted) { ears.Stop(); return; }
        claps = new();
        cutter = new();
        Task.Run(() => { try { ears.Start(); } catch (Exception) { } });
    }

    void Listen(float[] sound)
    {
        if (Settings.Current.Claps && claps.Hear(sound)) Dispatcher.UIThread.Post(Dictation.HandsFree);
        if (Settings.Current.WakeWords && cutter.Hear(sound) is { } said) Dispatcher.UIThread.Post(() => Dictation.Overheard(said));
    }

    public Today Today()
    {
        var (battery, charging) = Desktop.Battery();
        return new(DateTime.Now, Summary.Today, Summary.TopAppToday, Summary.Streak, Notes.All.Count(n => n.Date.Date == DateTime.Today), battery, charging);
    }

    public static void OpenMicrophoneSettings() => Desktop.Browse("ms-settings:privacy-microphone");
}
