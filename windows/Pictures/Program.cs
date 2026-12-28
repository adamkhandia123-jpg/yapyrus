using Avalonia;
using Avalonia.Controls;
using Avalonia.Headless;
using Avalonia.Media;
using Avalonia.Threading;
using Yapyrus;
using Yapyrus.Ui;

var folder = Directory.CreateDirectory(args.Length > 0 ? args[0] : "pictures").FullName;
Store.Folder = Path.Combine(Path.GetTempPath(), $"yapyrus-{Guid.NewGuid()}");
Settings.Current.Welcomed = true;
AppBuilder.Configure<App>().UseSkia().UseHeadless(new AvaloniaHeadlessPlatformOptions { UseHeadlessDrawing = false }).WithInterFont().SetupWithoutStarting();

// Made-up numbers.
var brain = new Brain { LooksForModels = false };
int[] shape = [420, 900, 1300, 260, 1800, 760, 1100];
var records = Enumerable.Range(0, 30).SelectMany(i => new[] { ("Microsoft Edge", 2), ("Outlook", 3), ("Notepad", 6) }.Select(a => new DictationRecord(DateTime.Today.AddDays(-i), shape[i % 7] / a.Item2, shape[i % 7] / a.Item2 / 2.3, a.Item1))).ToList();
foreach (var r in records) StatsLog.Add(r);
brain.Summary = new Summary(records, DateTime.Today);
foreach (var t in new[] { "Book the train before Friday", "Idea: a quiet mode that turns itself on during calls, and off again afterwards. Could follow the calendar.", "Milk, eggs, bread", "Ask about the garden", "The talk needs a stronger opening. Start with the demo, then explain how it works.", "Ring the dentist", "Paint: warm white, two tins" }) brain.Notes.Add(t);
brain.Words.Add("my address", "12 Example Street, London");
brain.Words.Add("work mode", "put Edge on the left and Notepad on the right", true);
foreach (var t in new[] { "Running ten minutes late, save me a seat.", "Can you send the slides over when you get a chance?", "Sounds good, see you then." }) brain.History.Add(t, "Outlook");

void Save(Window window, string name)
{
    for (var i = 0; i < 4; i++) { Dispatcher.UIThread.RunJobs(); AvaloniaHeadlessPlatform.ForceRenderTimerTick(); }
    window.CaptureRenderedFrame()!.Save(Path.Combine(folder, name + ".png"));
}

foreach (var (tag, w, h) in new[] { ("normal", 980.0, 840.0), ("full", 1920.0, 1040.0) })
{
    Paint.Still = true;
    var window = new MainWindow(brain) { Width = w, Height = h };
    window.Show();
    ((HomePage)window.PageOf(Yapyrus.Page.Home)).Hour = 11;
    foreach (var page in Enum.GetValues<Yapyrus.Page>()) { window.Go(page, false); Save(window, $"{tag}-{page}"); }
    window.Hide();
}

foreach (var step in Enumerable.Range(0, 4))
{
    var welcome = new Welcome(brain, false, () => { });
    var window = new Window { Width = 980, Height = 840, Content = welcome, FontFamily = Paint.Font, Background = Paint.Ink };
    window.Show();
    welcome.StepNumber = step;
    Save(window, $"welcome-{step}");
    window.Hide();
}

var looks = new StackPanel { Spacing = 6, Background = new SolidColorBrush(Color.FromRgb(96, 120, 160)) };
PanelView Panel(Look look, Phase phase, string words, string message = "", bool note = false) =>
    new() { Look = look, Width = 480, Height = 170, State = new() { Phase = phase, Words = words, Message = message, IsNote = note, Started = DateTime.Now.AddSeconds(-14) } };
foreach (var view in new[]
{
    Panel(Look.Pill, Phase.Listening, "Running ten minutes late, so please save me a seat near the window if there’s one left"),
    Panel(Look.Bottom, Phase.Transcribing, "", note: true), Panel(Look.Orb, Phase.Listening, "Can you send the slides over when you get a chance?"),
    Panel(Look.Edge, Phase.Listening, "The whole edge glows"), Panel(Look.Pill, Phase.Message, "", "You switched apps. Text copied"),
}) { view.Settle(); looks.Children.Add(view); }
var strip = new Window { Width = 480, Height = 880, Content = looks };
strip.Show();
Save(strip, "looks");
Console.WriteLine($"saved to {folder}");
