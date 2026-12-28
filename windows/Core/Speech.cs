using SherpaOnnx;

namespace Yapyrus;

/// Turns whatever a microphone gives into 16,000 samples a second, one channel.
/// A windowed-sinc filter, so high sounds don't fold back as noise. Keeps its place between chunks.
public sealed class Resampler(int from, int channels)
{
    const int Reach = 16;
    readonly double step = from / 16_000.0;
    readonly double cut = Math.Min(1, 16_000.0 / from);
    readonly List<float> held = [.. new float[Reach * 4]];
    double at = Reach * 4;

    public float[] Convert(ReadOnlySpan<float> interleaved)
    {
        for (var i = 0; i + channels <= interleaved.Length; i += channels)
        {
            float sum = 0;
            for (var c = 0; c < channels; c++) sum += interleaved[i + c];
            held.Add(sum / channels);
        }
        var span = Reach / cut;
        var made = new List<float>((int)(interleaved.Length / channels / step) + 2);
        for (; at + span < held.Count; at += step)
        {
            double total = 0, weights = 0;
            for (var i = (int)Math.Ceiling(at - span); i <= at + span; i++)
            {
                if (i < 0) continue;
                var x = (i - at) * cut;
                var weight = x == 0 ? 1 : Math.Sin(Math.PI * x) / (Math.PI * x) * (0.5 + 0.5 * Math.Cos(Math.PI * x / Reach));
                total += held[i] * weight;
                weights += weight;
            }
            made.Add((float)(total / weights));
        }
        var done = Math.Max(0, (int)(at - span) - 1);
        held.RemoveRange(0, done);
        at -= done;
        return made.ToArray();
    }
}

/// Turns sound into text on this PC. Nothing is ever downloaded or sent.
public sealed class Transcriber(string folder) : IDisposable
{
    readonly SemaphoreSlim turn = new(1);
    OfflineRecognizer? recognizer;

    public static string Folder { get; set; } = Path.Combine(AppContext.BaseDirectory, "speech");
    public bool IsThere => File.Exists(Path.Combine(folder, "encoder.int8.onnx"));

    void Load()
    {
        if (recognizer is not null) return;
        var c = new OfflineRecognizerConfig();
        c.ModelConfig.Transducer.Encoder = Path.Combine(folder, "encoder.int8.onnx");
        c.ModelConfig.Transducer.Decoder = Path.Combine(folder, "decoder.int8.onnx");
        c.ModelConfig.Transducer.Joiner = Path.Combine(folder, "joiner.int8.onnx");
        c.ModelConfig.Tokens = Path.Combine(folder, "tokens.txt");
        c.ModelConfig.ModelType = "nemo_transducer";
        // Half the processor, so the rest of the PC stays quick.
        c.ModelConfig.NumThreads = Math.Clamp(Environment.ProcessorCount / 2, 2, 8);
        c.DecodingMethod = "greedy_search";
        recognizer = new OfflineRecognizer(c);
        Run(new float[16_000]); // so the first real dictation is as quick as the rest
    }

    string Run(float[] samples)
    {
        using var stream = recognizer!.CreateStream();
        stream.AcceptWaveform(16_000, samples);
        recognizer.Decode(stream);
        return stream.Result.Text.Trim();
    }

    public async Task Prepare()
    {
        await turn.WaitAsync();
        try { await Task.Run(Load); } finally { turn.Release(); }
    }

    public async Task<string> Transcribe(float[] samples)
    {
        await turn.WaitAsync();
        try
        {
            return await Task.Run(() =>
            {
                Load();
                // Very short clips are padded with silence, which the model needs.
                if (samples.Length < 16_000) Array.Resize(ref samples, 16_000);
                return Run(samples);
            });
        }
        finally { turn.Release(); }
    }

    public void Dispose() => recognizer?.Dispose();
}

/// Reads a recording as it grows. Finished stretches are kept, so a long dictation is as quick to finish as a short one.
public sealed class RollingText(Func<float[], Task<string>> transcribe)
{
    const int Rate = 16_000;
    readonly List<string> finished = [];
    int done;
    public int Done => done;

    public async Task<string> Read(float[] samples, bool last = false)
    {
        while (Cut(samples, done) is { } cut)
        {
            var text = await transcribe(samples[done..cut]);
            if (text.Length > 0) finished.Add(text);
            done = cut;
        }
        var rest = samples.Length - done > (last ? 1_600 : 4_800) ? await transcribe(samples[done..]) : "";
        return string.Join(' ', finished.Append(rest).Where(t => t.Length > 0));
    }

    /// A good place to divide it: the middle of a pause, once there's plenty before it. Never in the middle of a word if it can be helped.
    public static int? Cut(float[] samples, int from)
    {
        const int least = 12 * Rate, most = 28 * Rate, frame = 320, pause = 20; // 0.4 seconds
        if (samples.Length - from < least + Rate) return null;
        var end = Math.Min(samples.Length, from + most);
        double peak = 0;
        var levels = new List<double>();
        for (var i = from; i + frame <= end; i += frame)
        {
            double energy = 0;
            for (var j = i; j < i + frame; j++) energy += samples[j] * samples[j];
            levels.Add(Math.Sqrt(energy / frame));
            peak = Math.Max(peak, levels[^1]);
        }
        var quiet = Math.Max(0.004, peak * 0.06);
        var run = 0;
        for (var i = least / frame; i < levels.Count; i++)
        {
            run = levels[i] < quiet ? run + 1 : 0;
            if (run == pause) return from + (i - pause / 2) * frame;
        }
        if (samples.Length - from < most) return null;
        // No pause for ages, so use the quietest moment near the end.
        var best = levels.Count - 1;
        for (var i = levels.Count - 250; i < levels.Count; i++) if (i > 0 && levels[i] < levels[best]) best = i;
        return from + best * frame;
    }
}
