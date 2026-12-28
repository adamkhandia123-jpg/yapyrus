using System.Speech.Synthesis;
using NAudio.CoreAudioApi;
using NAudio.Wave;

namespace Yapyrus;

/// Somewhere sound comes from. Tests use a recording instead of a microphone.
interface IMicrophone
{
    float Level { get; }
    void Start();
    float[] SoFar();
    float[] Stop();
}

/// Records the default microphone into memory. Nothing is written to disk.
sealed class Recorder : IMicrophone, IDisposable
{
    readonly object gate = new();
    readonly List<float> samples = [];
    WasapiCapture? capture;
    int session;
    float level;

    /// Called with sound as it arrives, for listening to be woken.
    public Action<float[]>? Heard;
    public bool Keep = true;
    public float Level { get { lock (gate) return level; } }
    public float[] SoFar() { lock (gate) return samples.ToArray(); }
    public bool IsOn => capture is not null;

    public void Start()
    {
        Stop();
        lock (gate) { samples.Clear(); level = 0; }
        var mine = ++session;
        var c = new WasapiCapture(WasapiCapture.GetDefaultCaptureDevice(), true, 30);
        var resampler = new Resampler(c.WaveFormat.SampleRate, c.WaveFormat.Channels);
        c.DataAvailable += (_, e) =>
        {
            if (mine != session) return;
            var sound = resampler.Convert(Floats(e.Buffer.AsSpan(0, e.BytesRecorded), c.WaveFormat));
            if (sound.Length == 0) return;
            float energy = 0;
            foreach (var s in sound) energy += s * s;
            var decibels = 20 * MathF.Log10(MathF.Max(MathF.Sqrt(energy / sound.Length), 1e-6f));
            lock (gate)
            {
                if (Keep) samples.AddRange(sound);
                level = Math.Clamp((decibels + 55) / 40, 0, 1);
            }
            Heard?.Invoke(sound);
        };
        // Unplugging a headset stops it with an error; carry on with the new microphone.
        c.RecordingStopped += (_, e) => { if (e.Exception is not null && mine == session) Task.Delay(300).ContinueWith(_ => Resume(mine)); };
        c.StartRecording();
        capture = c;
    }

    void Resume(int mine)
    {
        if (mine != session) return;
        var kept = SoFar();
        try { Start(); lock (gate) samples.InsertRange(0, kept); } catch (Exception) { }
    }

    public float[] Stop()
    {
        session++;
        var c = Interlocked.Exchange(ref capture, null);
        if (c is not null) Task.Run(() => { try { c.StopRecording(); c.Dispose(); } catch (Exception) { } });
        lock (gate) { var all = samples.ToArray(); samples.Clear(); level = 0; return all; }
    }

    internal static float[] Floats(ReadOnlySpan<byte> bytes, WaveFormat format)
    {
        var width = format.BitsPerSample / 8;
        var isFloat = format.Encoding == WaveFormatEncoding.IeeeFloat || (format is WaveFormatExtensible x && x.SubFormat == new Guid("00000003-0000-0010-8000-00aa00389b71"));
        var made = new float[bytes.Length / width];
        for (var i = 0; i < made.Length; i++)
        {
            var at = bytes[(i * width)..];
            made[i] = isFloat ? BitConverter.ToSingle(at) : width switch
            {
                2 => BitConverter.ToInt16(at) / 32768f,
                3 => ((at[0] << 8 | at[1] << 16 | at[2] << 24) >> 8) / 8388608f,
                _ => BitConverter.ToInt32(at) / 2147483648f,
            };
        }
        return made;
    }

    public void Dispose() => Stop();

    /// Reads the sound from a recording or video.
    public static float[] FromFile(string file, CancellationToken stop)
    {
        using WaveStream reader = file.EndsWith(".wav", StringComparison.OrdinalIgnoreCase) ? new WaveFileReader(file) : new MediaFoundationReader(file);
        var resampler = new Resampler(reader.WaveFormat.SampleRate, reader.WaveFormat.Channels);
        var made = new List<float>();
        var buffer = new byte[reader.WaveFormat.AverageBytesPerSecond / reader.WaveFormat.BlockAlign * reader.WaveFormat.BlockAlign];
        for (int n; (n = reader.Read(buffer, 0, buffer.Length)) > 0;)
        {
            stop.ThrowIfCancellationRequested();
            made.AddRange(resampler.Convert(Floats(buffer.AsSpan(0, n), reader.WaveFormat)));
        }
        return made.ToArray();
    }
}

/// Speaks with a voice that is already on the PC.
sealed class Speaker
{
    SpeechSynthesizer? voice;
    TaskCompletionSource? finished;

    public async Task Say(string text, Action<string> showing)
    {
        Hush();
        if (voice is null)
        {
            voice = new();
            voice.SetOutputToDefaultAudioDevice();
            voice.SelectVoiceByHints(VoiceGender.NotSet, VoiceAge.NotSet, 0, System.Globalization.CultureInfo.GetCultureInfo("en-GB"));
            voice.Rate = 1;
            voice.SpeakCompleted += (_, e) =>
            {
                // Without a speaker it gives up straight away. The words are then shown to read instead.
                if (e.Error is not null) finished?.TrySetException(e.Error); else finished?.TrySetResult();
            };
        }
        void Show(object? _, SpeakProgressEventArgs e) => showing(text[..Math.Min(text.Length, e.CharacterPosition + e.CharacterCount)]);
        voice.SpeakProgress += Show;
        finished = new(TaskCreationOptions.RunContinuationsAsynchronously);
        voice.SpeakAsync(text);
        try { await finished.Task; } finally { voice.SpeakProgress -= Show; }
    }

    public void Hush() { voice?.SpeakAsyncCancelAll(); finished?.TrySetResult(); }
}
