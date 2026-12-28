using System.Diagnostics;
using System.Runtime.InteropServices;

namespace Yapyrus;

/// Watches for the talk key. Windows can only offer every key or none, so ordinary keys do pass through here,
/// but all they do is mark the talk key as used in a shortcut. Nothing typed is stored, logged or passed on.
sealed class Keyboard : IDisposable
{
    /// Marks key presses Yapyrus makes itself, so it ignores them.
    public const nuint OwnTag = 0x59415059;
    const int KeyDown = 0x100, SysKeyDown = 0x104;

    public volatile Mode Mode = Mode.Idle;
    public event Action<KeyAction>? Pressed;
    public bool IsRunning { get; private set; }

    readonly KeyGesture gesture = new();
    readonly Win32.HookProc proc; // kept, so it isn't cleaned up while Windows still uses it
    uint thread;
    nint hook;

    public Keyboard() => proc = Receive;

    /// Has a thread of its own, so typing stays quick whatever the rest of the app is doing.
    public void Start()
    {
        using var ready = new ManualResetEventSlim();
        new Thread(() =>
        {
            thread = Win32.GetCurrentThreadId();
            hook = Win32.SetWindowsHookExW(13, proc, Win32.GetModuleHandleW(null), 0);
            IsRunning = hook != 0;
            ready.Set();
            while (Win32.GetMessageW(out _, 0, 0, 0) > 0) { }
            Win32.UnhookWindowsHookEx(hook);
        }) { IsBackground = true, Priority = ThreadPriority.Highest, Name = "Keyboard" }.Start();
        ready.Wait(2000);
    }

    public static int Code(TalkKey key) => key switch { TalkKey.RightAlt => 0xA5, TalkKey.RightShift => 0xA1, TalkKey.LeftAlt => 0xA4, _ => 0xA3 };
    static bool Held(int key) => (Win32.GetAsyncKeyState(key) & 0x8000) != 0;
    /// Whether it has been clicked since this was last asked.
    static bool Clicked() => (Win32.GetAsyncKeyState(1) | Win32.GetAsyncKeyState(2)) != 0;

    nint Receive(int code, nint message, nint info)
    {
        if (code < 0) return Win32.CallNextHookEx(hook, code, message, info);
        var e = Marshal.PtrToStructure<Win32.KeyInfo>(info);
        if (e.Extra == OwnTag) return Win32.CallNextHookEx(hook, code, message, info);

        var down = message is KeyDown or SysKeyDown;
        var chosen = Settings.Current.Key;
        var talk = e.Key == Code(chosen);
        // AltGr on many keyboards sends a pretend left Ctrl first. That isn't another key.
        if (chosen == TalkKey.RightAlt && e.Key == 0xA2 && (e.Scan & 0x200) != 0) return Win32.CallNextHookEx(hook, code, message, info);

        var others = false;
        foreach (var key in (ReadOnlySpan<int>)[0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5, 0x5B, 0x5C])
        {
            if (key == e.Key || (chosen == TalkKey.RightAlt && key == 0xA2)) continue;
            if (Held(key)) others = true;
        }
        var clicked = talk && Clicked();
        if (talk && down) clicked = false; // that only cleared earlier clicks
        var (action, swallow) = gesture.Handle(e.Key, down, talk, others, clicked, Stopwatch.GetTimestamp() / (double)Stopwatch.Frequency, Mode);
        if (action != KeyAction.None)
        {
            // Tapping Alt by itself would open the app's menu. A key that does nothing stops that.
            if (talk && chosen is TalkKey.RightAlt or TalkKey.LeftAlt) Keys.Send(0xE8);
            // Leave at once: the whole keyboard waits on this.
            ThreadPool.UnsafeQueueUserWorkItem(a => Pressed?.Invoke(a), action, false);
        }
        return swallow ? 1 : Win32.CallNextHookEx(hook, code, message, info);
    }

    public void Dispose() { if (thread != 0) Win32.PostThreadMessageW(thread, 0x12, 0, 0); }
}

/// Presses keys, as if you had.
static class Keys
{
    static Win32.Input Key(int key, bool up)
    {
        var extended = key is >= 0x21 and <= 0x2E or >= 0xAD and <= 0xB7;
        return new() { Type = 1, Of = new() { Key = new() { Key = (ushort)key, Flags = (up ? 2u : 0) | (extended ? 1u : 0), Extra = Keyboard.OwnTag } } };
    }

    /// The last is the key itself, and any before it are held down.
    public static bool Send(params int[] keys)
    {
        var inputs = keys.Select(k => Key(k, false)).Concat(keys.Reverse().Select(k => Key(k, true))).ToArray();
        return Win32.SendInput((uint)inputs.Length, inputs, Marshal.SizeOf<Win32.Input>()) == inputs.Length;
    }

    public static void Wheel(int amount)
    {
        Win32.Input[] turn = [new() { Type = 0, Of = new() { Mouse = new() { Data = amount, Flags = 0x800, Extra = Keyboard.OwnTag } } }];
        Win32.SendInput(1, turn, Marshal.SizeOf<Win32.Input>());
    }
}
