using System.Diagnostics;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Speech.AudioFormat;
using System.Speech.Synthesis;
using Avalonia;
using Avalonia.Threading;
using Yapyrus;
using Yapyrus.Ui;

namespace Yapyrus.Checks;

/// Plays a recording at the speed it was spoken, as if someone were talking.
sealed class Pretend : IMicrophone
{
    public float[] Sound = [];
    readonly Stopwatch clock = new();
    int Now => Math.Min(Sound.Length, (int)(clock.Elapsed.TotalSeconds * 16_000));
    public float Level { get { var n = Now; return !clock.IsRunning || n < 800 || n >= Sound.Length ? 0 : Math.Clamp(MathF.Sqrt(Sound[(n - 800)..n].Average(x => x * x)) * 6, 0, 1); } }
    public void Start() => clock.Restart();
    public float[] SoFar() => Sound[..Now];
    public float[] Stop() { var all = SoFar(); clock.Reset(); return all; }
}

static class Program
{
    static int failed;
    static string folder = "";
    static readonly StreamWriter log = new(Console.OpenStandardOutput()) { AutoFlush = true };
    static StreamWriter? file;

    static void Say(string line) { log.WriteLine(line); file!.WriteLine(line); file.Flush(); }
    static void Check(string what, bool ok, string detail = "") { if (!ok) failed++; Say($"{(ok ? "PASS" : "FAIL")}  {what}{(detail.Length > 0 ? $"  ({detail})" : "")}"); }

    static void Picture(string name)
    {
        try
        {
            var (_, all, _) = Win32.Display(Win32.MonitorFromPoint(default, 1));
            using var image = new Bitmap((int)all.Width, (int)all.Height);
            using (var g = Graphics.FromImage(image)) g.CopyFromScreen(0, 0, 0, 0, image.Size);
            image.Save(Path.Combine(folder, name + ".png"));
        }
        catch (Exception e) { Say($"INFO  no picture of {name}: {e.Message}"); }
    }

    /// Without Yapyrus's own mark, so it looks like a person pressing it.
    static void Key(int key, bool up)
    {
        Win32.Input[] one = [new() { Type = 1, Of = new() { Key = new() { Key = (ushort)key, Flags = (up ? 2u : 0) | (key is 0xA3 or 0xA5 ? 1u : 0) } } }];
        Win32.SendInput(1, one, Marshal.SizeOf<Win32.Input>());
    }
    static async Task Tap(int key) { Key(key, false); await Task.Delay(40); Key(key, true); await Task.Delay(60); }

    static float[] Speak(string text, string name)
    {
        var path = Path.Combine(folder, name + ".wav");
        using (var voice = new SpeechSynthesizer())
        {
            voice.SetOutputToWaveFile(path, new SpeechAudioFormatInfo(16_000, AudioBitsPerSample.Sixteen, AudioChannel.Mono));
            voice.Speak(text);
        }
        return Recorder.FromFile(path, default);
    }

    static async Task<bool> Until(Func<bool> done, double seconds) { for (var i = 0; i < seconds * 20; i++) { if (done()) return true; await Task.Delay(50); } return done(); }

    static async Task<string> AllText() { Keys.Send(0x11, 'A'); await Task.Delay(150); return await Paster.Selection() ?? ""; }

    [STAThread]
    static int Main(string[] arguments)
    {
        folder = Directory.CreateDirectory(arguments[0]).FullName;
        Transcriber.Folder = Path.GetFullPath(arguments[1]);
        Store.Folder = Path.Combine(Path.GetTempPath(), $"yapyrus-{Guid.NewGuid()}");
        file = new(Path.Combine(folder, "results.txt"));
        Settings.Current.Welcomed = true;
        Yapyrus.Program.Build().SetupWithoutStarting();
        var stop = new CancellationTokenSource(TimeSpan.FromMinutes(6));
        Dispatcher.UIThread.Post(async () =>
        {
            try { await Everything(); } catch (Exception e) { failed++; Say($"FAIL  stopped early: {e}"); }
            stop.Cancel();
        });
        Dispatcher.UIThread.MainLoop(stop.Token);
        Say(failed == 0 ? "ALL PASSED" : $"{failed} FAILED");
        return failed;
    }

    static async Task Everything()
    {
        var microphone = new Pretend();
        var brain = new Brain(microphone) { LooksForModels = false };
        MainWindow? window = null;
        brain.Show = page => (window ??= new(brain)).Open(page);

        var clock = Stopwatch.StartNew();
        await brain.Speech.Prepare();
        Check("Speech model loads", true, $"{clock.Elapsed.TotalSeconds:0.0}s");
        brain.Start();
        Check("Notices the keyboard", brain.Keyboard.IsRunning);

        brain.Show(Page.Home);
        await Task.Delay(2500);
        Picture("1-home");
        var (work, _, scale) = Win32.Display(Win32.MonitorFromPoint(default, 1));
        Win32.GetWindowRect(window!.TryGetPlatformHandle()!.Handle, out var place);
        Check("The whole window fits this screen", place.Top >= work.Y && place.Bottom <= work.Bottom + 8 * scale, $"{place.Box} in {work}");
        foreach (var page in new[] { Page.Notes, Page.Settings }) { brain.Show(page); await Task.Delay(1200); Picture($"2-{page}"); }
        window!.WindowState = Avalonia.Controls.WindowState.Maximized;
        await Task.Delay(700);
        Picture("3-maximised");
        window.WindowState = Avalonia.Controls.WindowState.Normal;
        window.Close();
        await Task.Delay(300);
        Check("Closing the window keeps it running", !window.IsVisible);

        // Dictate into Notepad.
        var (pad, problem) = await Desktop.Open("Notepad");
        Check("Opens an app by name", pad != 0, problem ?? Desktop.NameOf(pad) ?? "");
        Desktop.Forward(pad);
        await Task.Delay(800);
        Check("Brings it forward", Win32.GetForegroundWindow() == pad, Desktop.NameOf(Win32.GetForegroundWindow()) ?? "");
        await Paster.Copy("keep me");
        microphone.Sound = Speak("Please send the report to the team tomorrow morning, and ask them to reply by Friday.", "sentence");
        await Tap(0xA3);
        Check("One tap starts listening", await Until(() => brain.Dictation.Mode == Mode.Listening, 1));
        await Task.Delay((int)(microphone.Sound.Length / 16.0) + 300);
        Picture("4-listening");
        Check("The app you're typing in keeps the keyboard", Win32.GetForegroundWindow() == pad);
        clock.Restart();
        await Tap(0x0D);
        Check("Enter finishes it", await Until(() => brain.Dictation.Mode == Mode.Idle, 15), $"{clock.Elapsed.TotalSeconds:0.00}s");
        Picture("5-sent");
        await Task.Delay(1200);
        var text = await AllText();
        Check("The words land in Notepad", text.Contains("report", StringComparison.OrdinalIgnoreCase) && text.Contains("Friday", StringComparison.OrdinalIgnoreCase), text);
        await Task.Delay(300);
        Keys.Send(0x23);
        Keys.Send(0x11, 'V');
        await Task.Delay(300);
        text = await AllText();
        Check("Your clipboard is put back", text.Contains("keep me"), text.Replace("\r", " ").Replace("\n", " "));
        Check("Enter was pressed once, after the words", text.Replace("\r\n", "\n").Replace('\r', '\n').Split('\n').Length == 2, text.Replace("\r", "\\r").Replace("\n", "\\n"));
        Check("Counts the words", brain.Summary.Words > 10, $"{brain.Summary.Words} words at {brain.Summary.WordsPerMinute} a minute, into {brain.Summary.TopApps.FirstOrDefault()?.App}");

        // Shortcuts and holding must never set it off.
        Key(0xA3, false); await Task.Delay(30); await Tap('A'); Key(0xA3, true); await Task.Delay(200);
        Check("Ctrl and a letter doesn't start it", brain.Dictation.Mode == Mode.Idle);
        Key(0xA3, false); await Task.Delay(700); Key(0xA3, true); await Task.Delay(200);
        Check("Holding the key doesn't start it", brain.Dictation.Mode == Mode.Idle);

        await Tap(0xA3); await Task.Delay(500); await Tap(0x1B); await Task.Delay(300);
        Check("Esc cancels", brain.Dictation.Mode == Mode.Idle);

        await Task.Delay(900);
        await Tap(0xA3); await Tap(0xA3);
        await Task.Delay((int)(microphone.Sound.Length / 16.0) + 200);
        Picture("6-note");
        await Tap(0xA3);
        await Until(() => brain.Dictation.Mode == Mode.Idle, 15);
        Check("Two taps save a note", brain.Notes.All.Count == 1 && brain.Notes.All[0].Text.Contains("report"), brain.Notes.All.FirstOrDefault()?.Text ?? "nothing");

        foreach (var look in new[] { Look.Bottom, Look.Cursor, Look.Orb, Look.Edge })
        {
            Settings.Current.Look = look;
            Desktop.Forward(pad);
            await Task.Delay(1100);
            await Tap(0xA3); await Task.Delay(2600); Picture($"7-{look}"); await Tap(0x1B);
        }
        Settings.Current.Look = Look.Pill;
        await Task.Delay(900);

        // By voice, all the way through.
        microphone.Sound = Speak("Papyrus, maximize.", "command");
        Desktop.Forward(pad);
        await Tap(0xA3);
        await Task.Delay((int)(microphone.Sound.Length / 16.0) + 300);
        await Tap(0xA3);
        await Until(() => brain.Dictation.Mode == Mode.Idle, 15);
        await Task.Delay(500);
        Say($"INFO  said \"Papyrus, maximize\", window is {(Win32.IsZoomed(pad) ? "" : "not ")}maximised; heard \"{await brain.Speech.Transcribe(microphone.Sound)}\"");

        var area = Win32.Display(Win32.MonitorFromWindow(pad, 2)).Work;
        Check("Moves windows", Desktop.Move(pad, Place.Left));
        await Task.Delay(500);
        Win32.DwmGetWindowAttribute(pad, 9, out var at, 16);
        Check("Exactly half the screen", Math.Abs(at.Box.X - area.X) <= 2 && Math.Abs(at.Box.Width - area.Width / 2) <= 2 && Math.Abs(at.Box.Height - area.Height) <= 2, $"{at.Box} in {area}");
        Picture("8-left");
        Check("Maximises", Desktop.Move(pad, Place.Full) && Win32.IsZoomed(pad));
        Check("Doesn't press what isn't there", !await Desktop.Click(pad, "No such button"));
        clock.Restart();
        Check("Presses a button by name", await Desktop.Click(pad, "File"), $"{clock.Elapsed.TotalSeconds:0.00}s");
        await Task.Delay(500);
        Picture("9-menu");
        Keys.Send(0x1B); Keys.Send(0x1B);

        // Recordings of other kinds.
        var wav = Path.Combine(folder, "sentence.wav");
        foreach (var kind in new[] { "mp3", "m4a" })
        {
            try
            {
                var made = Path.Combine(folder, "sentence." + kind);
                using (var reader = new NAudio.Wave.WaveFileReader(wav))
                using (var better = new NAudio.Wave.MediaFoundationResampler(reader, new NAudio.Wave.WaveFormat(44_100, 2)))
                    if (kind == "mp3") NAudio.Wave.MediaFoundationEncoder.EncodeToMp3(better, made); else NAudio.Wave.MediaFoundationEncoder.EncodeToAac(better, made);
                var heard = await brain.Speech.Transcribe(Recorder.FromFile(made, default));
                Check($"Reads {kind} files", heard.Contains("report", StringComparison.OrdinalIgnoreCase), heard);
            }
            catch (Exception e) { Say($"INFO  {kind} couldn't be tested here: {e.Message}"); }
        }

        try { var real = new Recorder(); real.Start(); await Task.Delay(500); Say($"INFO  a real microphone gave {real.Stop().Length} samples"); }
        catch (Exception e) { Say($"INFO  no microphone here, and it said so: {e.GetType().Name} {e.HResult:X8} {e.Message}"); }
        clock.Restart();
        brain.Dictation.Brief();
        await Until(() => brain.Dictation.Mode == Mode.Answering, 2);
        await Task.Delay(1500);
        Picture("10-speaking");
        Check("The spoken update stays long enough to read", await Until(() => brain.Dictation.Mode == Mode.Idle, 40) && clock.Elapsed.TotalSeconds > 3, $"{clock.Elapsed.TotalSeconds:0.0}s");

        Desktop.OpensAtLogin = true;
        var set = Desktop.OpensAtLogin;
        Desktop.OpensAtLogin = false;
        Check("Can open when you sign in, and stop", set && !Desktop.OpensAtLogin);
        Check("No internet connections", Network.Connections() == 0);

        async Task<double> Busy(double seconds)
        {
            using var me = Process.GetCurrentProcess();
            var before = me.TotalProcessorTime;
            await Task.Delay(TimeSpan.FromSeconds(seconds));
            me.Refresh();
            return (me.TotalProcessorTime - before).TotalSeconds / seconds * 100;
        }
        await Task.Delay(1500);
        var resting = await Busy(6);
        Check("Costs next to nothing while it waits", resting < 2, $"{resting:0.0}% of one processor core");
        brain.Show(Page.Home);
        await Task.Delay(2500);
        Say($"INFO  with the home page open and moving: {await Busy(5):0.0}% of one core, {Environment.WorkingSet / 1048576} MB of memory");
        window.Go(Page.Words, true);
        await Task.Delay(1500);
        Say($"INFO  with a still page open: {await Busy(4):0.0}% of one core");
        foreach (var p in Process.GetProcessesByName("notepad")) p.Kill();
    }
}
