using System.Runtime.InteropServices;

namespace Yapyrus;

/// Pastes into the active text box, then puts back whatever was on the clipboard.
static class Paster
{
    const uint UnicodeText = 13;
    const int Ctrl = 0x11;

    static async Task<bool> Open()
    {
        // Another app may be using it for a moment.
        for (var i = 0; i < 20; i++) { if (Win32.OpenClipboard(0)) return true; await Task.Delay(10); }
        return false;
    }

    static nint Memory(byte[] data)
    {
        var memory = Win32.GlobalAlloc(2, (nuint)data.Length);
        Marshal.Copy(data, 0, Win32.GlobalLock(memory), data.Length);
        Win32.GlobalUnlock(memory);
        return memory;
    }

    static void Put(uint format, byte[] data) { var memory = Memory(data); if (Win32.SetClipboardData(format, memory) == 0) Win32.GlobalFree(memory); }

    static byte[]? Take(uint format)
    {
        var memory = Win32.GetClipboardData(format);
        if (memory == 0) return null;
        var size = (int)Math.Min(Win32.GlobalSize(memory), int.MaxValue);
        var at = Win32.GlobalLock(memory);
        if (at == 0 || size == 0) return null;
        var data = new byte[size];
        Marshal.Copy(at, data, 0, size);
        Win32.GlobalUnlock(memory);
        return data;
    }

    /// Pictures drawn by Windows itself can't be copied this way, but they come with a plain version that can.
    static bool CanKeep(uint format) => format is not (2 or 3 or 9 or 14) && format is < 0x80 or > 0x8E && format is < 0x300 or > 0x3FF;

    static List<(uint Format, byte[] Data)> Everything()
    {
        var all = new List<(uint, byte[])>();
        long total = 0;
        for (var f = Win32.EnumClipboardFormats(0); f != 0; f = Win32.EnumClipboardFormats(f))
            if (CanKeep(f) && total < 100_000_000 && Take(f) is { } data) { all.Add((f, data)); total += data.Length; }
        return all;
    }

    static void PutText(string text, bool passing)
    {
        Win32.EmptyClipboard();
        Put(UnicodeText, [.. System.Text.Encoding.Unicode.GetBytes(text), 0, 0]);
        if (!passing) return;
        // Asks Windows not to keep it in the clipboard history, or copy it to your other devices.
        Put(Win32.RegisterClipboardFormatW("ExcludeClipboardContentFromMonitorProcessing"), new byte[4]);
        Put(Win32.RegisterClipboardFormatW("CanIncludeInClipboardHistory"), new byte[4]);
        Put(Win32.RegisterClipboardFormatW("CanUploadToCloudClipboard"), new byte[4]);
    }

    static async Task Restore(List<(uint Format, byte[] Data)> saved, uint change)
    {
        if (Win32.GetClipboardSequenceNumber() != change || !await Open()) return; // something newer was copied
        Win32.EmptyClipboard();
        foreach (var (format, data) in saved) Put(format, data);
        Win32.CloseClipboard();
    }

    public static async Task<bool> Paste(string text)
    {
        if (!await Open()) return false;
        var saved = Everything();
        PutText(text, passing: true);
        Win32.CloseClipboard();
        var change = Win32.GetClipboardSequenceNumber();
        var sent = Keys.Send(Ctrl, 'V');
        _ = Task.Run(async () => { await Task.Delay(900); await Restore(saved, change); });
        return sent;
    }

    public static async Task Copy(string text)
    {
        if (!await Open()) return;
        PutText(text, passing: false);
        Win32.CloseClipboard();
    }

    /// Copies whatever is selected in the active app, leaving the clipboard as it was.
    public static async Task<string?> Selection()
    {
        if (!await Open()) return null;
        var saved = Everything();
        Win32.CloseClipboard();
        var before = Win32.GetClipboardSequenceNumber();
        Keys.Send(Ctrl, 'C');
        for (var i = 0; i < 40 && Win32.GetClipboardSequenceNumber() == before; i++) await Task.Delay(20);
        if (Win32.GetClipboardSequenceNumber() == before) return null;
        await Task.Delay(40);
        string? text = null;
        if (await Open()) { if (Take(UnicodeText) is { } data) text = System.Text.Encoding.Unicode.GetString(data).Split('\0')[0].Trim(); Win32.CloseClipboard(); }
        await Restore(saved, Win32.GetClipboardSequenceNumber());
        return string.IsNullOrEmpty(text) ? null : text;
    }

    public static void Enter() => Keys.Send(0x0D);

    public static void Press(Press key) => Keys.Send(key switch
    {
        Yapyrus.Press.SelectAll => [Ctrl, 'A'], Yapyrus.Press.Copy => [Ctrl, 'C'], Yapyrus.Press.Paste => [Ctrl, 'V'], Yapyrus.Press.Cut => [Ctrl, 'X'],
        Yapyrus.Press.Undo => [Ctrl, 'Z'], Yapyrus.Press.Redo => [Ctrl, 'Y'], Yapyrus.Press.NewTab => [Ctrl, 'T'], _ => [Ctrl, 'W'],
    });

    public static void Play(Media key) => Keys.Send(key switch
    {
        Media.Louder => 0xAF, Media.Quieter => 0xAE, Media.Mute => 0xAD, Media.PlayPause => 0xB3, Media.Next => 0xB0, _ => 0xB1,
    });
}
