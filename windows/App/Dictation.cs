using Avalonia.Threading;
using Yapyrus.Ui;

namespace Yapyrus;

/// One dictation, from the key press to the words landing in your app. Everything here runs on the main thread.
sealed class Dictation(Brain brain)
{
    readonly IMicrophone recorder = brain.Microphone;
    readonly Speaker speaker = new();
    PanelWindow? panel;
    RollingText? rolling;
    Mode mode;
    bool sendWhenDone, handsFree, heardWords;
    int session;

    PanelWindow Panel => panel ??= new();
    PanelState State => Panel.State;
    static Settings Set => Settings.Current;

    public Mode Mode
    {
        get => mode;
        private set { mode = value; brain.Keyboard.Mode = value; brain.ListenToWake(); }
    }

    public void Handle(KeyAction action)
    {
        switch (action, Mode)
        {
            case (KeyAction.Toggle, Mode.Idle): Begin(); break;
            case (KeyAction.Toggle, Mode.Listening): _ = Finish(false); break;
            case (KeyAction.Second, Mode.Listening):
                if (Set.Twice == DoubleTap.Note) State.IsNote = true;
                else if (Set.Twice == DoubleTap.Assistant) handsFree = State.IsCommand = true;
                else Cancel();
                break;
            case (KeyAction.Send, Mode.Listening): _ = Finish(true); break;
            case (KeyAction.Send, Mode.Transcribing): sendWhenDone = true; break;
            case (KeyAction.Cancel, Mode.Listening): Cancel(); break;
            case (KeyAction.Cancel, Mode.Answering): speaker.Hush(); break;
            case (KeyAction.Toggle, Mode.Answering): speaker.Hush(); break;
        }
    }

    public void Note() { if (Mode == Mode.Idle) Begin(note: true); }
    public void HandsFree() { if (Mode == Mode.Idle) Begin(hands: true); }

    void Open()
    {
        State.Words = "";
        State.Phase = Phase.Listening;
        State.IsNote = State.IsCommand = false;
        State.Started = DateTime.Now;
        Panel.Present();
    }

    async void Begin(bool note = false, bool hands = false)
    {
        var mine = ++session;
        Mode = Mode.Listening;
        sendWhenDone = heardWords = false;
        handsFree = hands;
        rolling = new(brain.Speech.Transcribe);
        Open();
        State.IsNote = note;
        State.IsCommand = hands;
        State.Level = () => recorder.Level;
        if (!brain.Speech.IsThere) { Mode = Mode.Idle; Say("The speech model is missing. Download Yapyrus again", 4); return; }

        try { await Task.Run(recorder.Start); }
        catch (Exception e)
        {
            if (mine != session) return;
            Mode = Mode.Idle;
            if (e is UnauthorizedAccessException || e.HResult == unchecked((int)0x80070005))
            {
                Say("Allow the microphone, then try again", 3);
                Brain.OpenMicrophoneSettings();
            }
            else Say("No microphone found", 2.5);
            return;
        }
        // Cancelled while the microphone was still starting.
        if (mine != session || Mode != Mode.Listening) { if (mine == session) recorder.Stop(); return; }

        _ = ShowWords(mine);
        var start = DateTime.Now;
        DateTime? lastSound = null;
        while (true)
        {
            await Task.Delay(100);
            if (mine != session || Mode != Mode.Listening) return;
            var waited = (DateTime.Now - start).TotalSeconds;
            if (handsFree)
            {
                if (recorder.Level > 0.42) lastSound = DateTime.Now;
                if (lastSound is { } at) { if ((DateTime.Now - at).TotalSeconds > 1.3) { _ = Finish(false); return; } }
                else if (waited > 6) { Cancel(); return; }
            }
            // Probably started by accident, so don't leave the microphone on.
            if (!heardWords && waited > 60) { Cancel("Nothing heard, so it stopped"); return; }
        }
    }

    /// Re-reads the recording as it grows, so the words appear while you speak.
    async Task ShowWords(int mine)
    {
        var seen = 0;
        var previous = "";
        var wasQuiet = false;
        var reader = rolling!;
        while (true)
        {
            await Task.Delay(350);
            if (mine != session || Mode != Mode.Listening) return;
            var samples = recorder.SoFar();
            if (samples.Length - seen < 4_000 || samples.Length < 9_600) continue;
            // One more look after you pause confirms the last word; then it rests until you speak.
            var quiet = true;
            for (var i = seen; i < samples.Length && quiet; i++) quiet = Math.Abs(samples[i]) < 0.012f;
            seen = samples.Length;
            if (quiet && wasQuiet) continue;
            wasQuiet = quiet;

            string text;
            try { text = await reader.Read(samples); } catch (Exception) { continue; }
            if (mine != session || Mode != Mode.Listening) return;
            if (text.Length == 0) continue;
            heardWords = true;
            var steady = LiveText.Steady(text, previous);
            previous = text;
            if (steady.Length == 0) continue;
            if (!State.IsNote && Set.Commands && Command.Request(steady) is not null) State.IsCommand = true;
            State.Words = LiveText.Tail(Set.TidyUp ? TidyUp.Clean(steady) : steady);
        }
    }

    void Cancel(string? saying = null)
    {
        Mode = Mode.Idle;
        recorder.Stop();
        if (saying is null) Close(0); else Say(saying, 2.5);
    }

    async Task Finish(bool send)
    {
        Mode = Mode.Transcribing;
        sendWhenDone = send;
        State.Phase = Phase.Transcribing;
        var target = Win32.GetForegroundWindow();
        var samples = recorder.Stop();
        try
        {
            var heard = await rolling!.Read(samples, last: true);
            var tidy = Set.TidyUp ? TidyUp.Clean(heard) : heard;
            if (handsFree && tidy.Length == 0) { Close(0); return; }
            if (!State.IsNote && CommandIn(tidy) is { } command)
            {
                State.IsCommand = true;
                if (!await Perform(command, target)) brain.History.Add(tidy, Desktop.NameOf(target));
                return;
            }
            var text = brain.Words.Apply(tidy);
            if (text.Length == 0) { Say("Didn’t catch that", 1.5); return; }
            if (State.IsNote)
            {
                brain.Notes.Add(text);
                Record(text, samples, "Yapyrus");
                Done(Phase.Pasted);
                return;
            }

            var app = Desktop.NameOf(target);
            brain.History.Add(text, app);
            if (Win32.GetForegroundWindow() != target) { await Paster.Copy(text); Say("You switched apps. Text copied", 3); return; }
            if (!await Paster.Paste(text)) { await Paster.Copy(text); Say("That app won’t allow pasting. Text copied", 3); return; }
            Record(text, samples, app);
            // Give the app time to take the text before pressing Enter.
            await Task.Delay(180);
            if (sendWhenDone && Win32.GetForegroundWindow() == target) { Paster.Enter(); Done(Phase.Sent); }
            else Done(Phase.Pasted);
        }
        catch (Exception) { Say("Something went wrong. Try again", 2.5); }
        finally
        {
            rolling = null; // it holds on to what was said
            if (Mode == Mode.Transcribing) Mode = Mode.Idle;
        }
    }

    Command? CommandIn(string said)
    {
        var own = brain.Words.CommandFor(Command.Request(said) ?? said);
        if (handsFree) return own ?? Command.HandsFree(said);
        // Your own commands work with or without the name.
        return Set.Commands ? own ?? Command.Parse(said) : null;
    }

    /// Something overheard while waiting to be woken. Usually it's nothing to do with Yapyrus, and is forgotten.
    public async void Overheard(float[] samples)
    {
        if (Mode != Mode.Idle) return;
        string heard;
        try { heard = await brain.Speech.Transcribe(samples); } catch (Exception) { return; }
        if (Mode != Mode.Idle || Wake.Rest(heard, Set.Phrase) is not { } rest) return;
        // "Wake up, daddy's home" says it all in one go.
        if (rest.Length == 0 || (brain.Words.CommandFor(rest) ?? Command.HandsFree(rest)) is not { } command) { HandsFree(); return; }
        session++;
        Mode = Mode.Transcribing;
        Open();
        State.IsCommand = true;
        State.Phase = Phase.Transcribing;
        try { await Perform(command, Win32.GetForegroundWindow()); }
        catch (Exception) { Say("Something went wrong. Try again", 2.5); }
        finally { Mode = Mode.Idle; }
    }

    /// Returns false if it couldn't be done, after saying why.
    async Task<bool> Perform(Command command, nint target)
    {
        switch (command)
        {
            case Command.ShowNotes: brain.Show(Page.Notes); break;
            case Command.ShowHome: brain.Show(Page.Home); break;
            case Command.Briefing b: await Speak(brain.Today().Briefing(b.Home)); return true;
            case Command.Ask a: await Speak(await Reply(a.Question)); return true;
            case Command.Rewrite r:
                if (await Paster.Selection() is not { } selected) { Say("Select some text first", 2.5); return false; }
                string made;
                try { made = await LocalAI.Rewrite(selected, r.How); }
                catch (NoModel) { Say("Needs LM Studio or Ollama running", 3); return false; }
                catch (Exception) { Say("Couldn’t rewrite that", 2.5); return false; }
                if (Win32.GetForegroundWindow() != target) { await Paster.Copy(made); Say("You switched apps. Text copied", 3); return true; }
                await Paster.Paste(made);
                break;
            default:
                if (await Run(command, target) is { } problem) { Say(problem, 2.5); return false; }
                break;
        }
        Done(Phase.Pasted);
        return true;
    }

    /// Returns a message to show if it couldn't be done.
    static async Task<string?> Run(Command command, nint target)
    {
        switch (command)
        {
            case Command.Several all:
                foreach (var step in all.Steps) if (await Run(step, target) is { } problem) return problem;
                return null;
            case Command.Open o: return (await Desktop.Open(o.App)).Problem;
            case Command.Move m:
                if (m.App is not null)
                {
                    var (window, missing) = await Desktop.Open(m.App);
                    if (missing is not null) return missing;
                    target = window;
                }
                return Desktop.Move(target, m.Place) ? null : m.Place == Place.NextScreen ? "There’s only one screen" : "That window can’t be moved";
            case Command.Click c: return await Desktop.Click(target, c.Name) ? null : $"Couldn’t find “{c.Name}”";
            case Command.Glide g: await Desktop.Glide(g.Way); return null;
            case Command.Search s: Desktop.Browse("https://www.google.com/search?q=" + Uri.EscapeDataString(s.Query)); return null;
            case Command.Keys k: Paster.Press(k.Key); await Task.Delay(60); return null;
            case Command.Play p: Paster.Play(p.Key); return null;
            default: return "Say that one by itself";
        }
    }

    async Task<string> Reply(string question)
    {
        var today = brain.Today();
        if (today.Answer(question) is { } known) return known;
        try { return await LocalAI.Answer(question, today.Briefing(false)); }
        catch (NoModel) { return "I need a model in LM Studio or Ollama to answer that."; }
        catch (Exception) { return "Sorry, I couldn't work that out."; }
    }

    /// Gives the update without being asked out loud, for the button in Settings.
    public async void Brief()
    {
        if (Mode != Mode.Idle) return;
        session++;
        Open();
        await Speak(brain.Today().Briefing(false));
    }

    async Task Speak(string text)
    {
        Mode = Mode.Answering;
        State.Words = "";
        State.Phase = Phase.Answering;
        // The voice doesn't share its loudness, so the bars follow a gentle speech-like rhythm.
        State.Level = () =>
        {
            var t = Environment.TickCount64 / 1000.0;
            return 0.28 + 0.3 * Math.Abs(Math.Sin(t * 5.3)) * Math.Abs(Math.Sin(t * 1.9)) + Random.Shared.NextDouble() * 0.22;
        };
        try { await speaker.Say(text, soFar => Dispatcher.UIThread.Post(() => State.Words = soFar)); }
        catch (Exception)
        {
            // No voice on this PC, so give them time to read it.
            State.Words = text;
            await Task.Delay(1500 + text.Length * 45);
        }
        Mode = Mode.Idle;
        Close(0.8);
    }

    void Record(string text, float[] samples, string? app)
    {
        try { StatsLog.Add(new(DateTime.Now, Phrase.WordCount(text), samples.Length / 16_000.0, app)); } catch (IOException) { }
        brain.Refresh();
    }

    void Done(Phase phase) { State.Phase = phase; Close(0.9); }
    void Say(string message, double seconds) { State.Message = message; State.Phase = Phase.Message; Close(seconds); }

    async void Close(double seconds)
    {
        var mine = session;
        await Task.Delay(TimeSpan.FromSeconds(seconds));
        if (mine == session) State.Phase = Phase.Hidden;
    }
}
