using System.Runtime.InteropServices;
using System.Text;

namespace Yapyrus;

/// The Windows functions Yapyrus calls, in one place.
static class Win32
{
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; public readonly Box Box => new(Left, Top, Right - Left, Bottom - Top); }
    [StructLayout(LayoutKind.Sequential)] public struct Point { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] public struct Msg { public nint Window; public uint Message; public nuint W; public nint L; public uint Time; public Point At; }
    [StructLayout(LayoutKind.Sequential)] public struct KeyInfo { public int Key, Scan, Flags, Time; public nuint Extra; }
    [StructLayout(LayoutKind.Sequential)] public struct MonitorInfo { public int Size; public Rect All, Work; public uint Flags; }
    [StructLayout(LayoutKind.Sequential)] public struct Power { public byte Plugged, Flag, Percent, Saver; public int Left, Full; }
    [StructLayout(LayoutKind.Sequential)]
    public struct GuiThread { public int Size, Flags; public nint Active, Focus, Capture, MenuOwner, MoveSize, Caret; public Rect CaretAt; }

    [StructLayout(LayoutKind.Sequential)] public struct KeyInput { public ushort Key, Scan; public uint Flags, Time; public nuint Extra; }
    [StructLayout(LayoutKind.Sequential)] public struct MouseInput { public int X, Y, Data; public uint Flags, Time; public nuint Extra; }
    [StructLayout(LayoutKind.Explicit)] public struct Either { [FieldOffset(0)] public KeyInput Key; [FieldOffset(0)] public MouseInput Mouse; }
    [StructLayout(LayoutKind.Sequential)] public struct Input { public uint Type; public Either Of; }

    public delegate nint HookProc(int code, nint message, nint info);
    public delegate bool MonitorProc(nint monitor, nint dc, ref Rect rect, nint data);

    [DllImport("user32", SetLastError = true)] public static extern nint SetWindowsHookExW(int kind, HookProc proc, nint module, uint thread);
    [DllImport("user32")] public static extern bool UnhookWindowsHookEx(nint hook);
    [DllImport("user32")] public static extern nint CallNextHookEx(nint hook, int code, nint message, nint info);
    [DllImport("user32")] public static extern int GetMessageW(out Msg message, nint window, uint low, uint high);
    [DllImport("user32")] public static extern bool PostThreadMessageW(uint thread, uint message, nuint w, nint l);
    [DllImport("kernel32")] public static extern uint GetCurrentThreadId();
    [DllImport("kernel32", CharSet = CharSet.Unicode)] public static extern nint GetModuleHandleW(string? name);
    [DllImport("user32")] public static extern short GetAsyncKeyState(int key);
    [DllImport("user32", SetLastError = true)] public static extern uint SendInput(uint count, Input[] inputs, int size);

    [DllImport("user32")] public static extern nint GetForegroundWindow();
    [DllImport("user32")] public static extern bool SetForegroundWindow(nint window);
    [DllImport("user32")] public static extern uint GetWindowThreadProcessId(nint window, out uint process);
    [DllImport("user32")] public static extern bool GetGUIThreadInfo(uint thread, ref GuiThread info);
    [DllImport("user32")] public static extern bool ClientToScreen(nint window, ref Point point);
    [DllImport("user32")] public static extern bool GetCursorPos(out Point point);
    [DllImport("user32")] public static extern bool IsWindowVisible(nint window);
    [DllImport("user32")] public static extern bool IsIconic(nint window);
    [DllImport("user32")] public static extern bool IsZoomed(nint window);
    [DllImport("user32")] public static extern bool ShowWindow(nint window, int how);
    [DllImport("user32")] public static extern bool GetWindowRect(nint window, out Rect rect);
    [DllImport("user32")] public static extern bool SetWindowPos(nint window, nint after, int x, int y, int width, int height, uint flags);
    [DllImport("user32")] public static extern nint GetWindow(nint window, uint which);
    [DllImport("user32")] public static extern int GetWindowTextLengthW(nint window);
    public delegate bool WindowProc(nint window, nint data);
    [DllImport("user32")] public static extern bool EnumWindows(WindowProc proc, nint data);
    [DllImport("user32", EntryPoint = "GetWindowLongPtrW")] public static extern nint GetStyle(nint window, int which);
    [DllImport("user32", EntryPoint = "SetWindowLongPtrW")] public static extern nint SetStyle(nint window, int which, nint value);
    [DllImport("dwmapi")] public static extern int DwmGetWindowAttribute(nint window, int what, out Rect value, int size);
    [DllImport("user32")] public static extern nint MonitorFromWindow(nint window, uint how);
    [DllImport("user32")] public static extern nint MonitorFromPoint(Point point, uint how);
    [DllImport("user32")] public static extern bool GetMonitorInfoW(nint monitor, ref MonitorInfo info);
    [DllImport("user32")] public static extern bool EnumDisplayMonitors(nint dc, nint clip, MonitorProc proc, nint data);
    [DllImport("shcore")] public static extern int GetDpiForMonitor(nint monitor, int kind, out uint x, out uint y);

    [DllImport("user32", SetLastError = true)] public static extern bool OpenClipboard(nint window);
    [DllImport("user32")] public static extern bool CloseClipboard();
    [DllImport("user32")] public static extern bool EmptyClipboard();
    [DllImport("user32")] public static extern uint EnumClipboardFormats(uint format);
    [DllImport("user32")] public static extern nint GetClipboardData(uint format);
    [DllImport("user32")] public static extern nint SetClipboardData(uint format, nint memory);
    [DllImport("user32")] public static extern uint GetClipboardSequenceNumber();
    [DllImport("user32", CharSet = CharSet.Unicode)] public static extern uint RegisterClipboardFormatW(string name);
    [DllImport("kernel32")] public static extern nint GlobalAlloc(uint flags, nuint size);
    [DllImport("kernel32")] public static extern nint GlobalLock(nint memory);
    [DllImport("kernel32")] public static extern bool GlobalUnlock(nint memory);
    [DllImport("kernel32")] public static extern nuint GlobalSize(nint memory);
    [DllImport("kernel32")] public static extern nint GlobalFree(nint memory);
    [DllImport("kernel32")] public static extern bool GetSystemPowerStatus(out Power power);
    [DllImport("kernel32")] public static extern bool AttachConsole(int process);

    /// Where a window can go on the display it's on, leaving out the taskbar.
    public static (Box Work, Box All, double Scale) Display(nint monitor)
    {
        var info = new MonitorInfo { Size = Marshal.SizeOf<MonitorInfo>() };
        GetMonitorInfoW(monitor, ref info);
        return (info.Work.Box, info.All.Box, GetDpiForMonitor(monitor, 0, out var dpi, out _) == 0 ? dpi / 96.0 : 1);
    }

    /// The display with the window being used, or the pointer if there isn't one.
    public static nint DisplayInUse()
    {
        var front = GetForegroundWindow();
        if (front != 0) return MonitorFromWindow(front, 2);
        GetCursorPos(out var at);
        return MonitorFromPoint(at, 2);
    }

    /// Lets clicks through, and never takes the keyboard away from the app you're typing in.
    public static void MakeGhost(nint window) =>
        SetStyle(window, -20, GetStyle(window, -20) | 0x08000000 /* no activate */ | 0x20 /* transparent */ | 0x80 /* tool */ | 0x80000 /* layered */ | 0x8 /* topmost */);

    public static (Box Caret, nint Monitor)? Caret()
    {
        var thread = GetWindowThreadProcessId(GetForegroundWindow(), out _);
        var info = new GuiThread { Size = Marshal.SizeOf<GuiThread>() };
        if (thread == 0 || !GetGUIThreadInfo(thread, ref info) || info.Caret == 0) return null;
        var at = new Point { X = info.CaretAt.Left, Y = info.CaretAt.Top };
        ClientToScreen(info.Caret, ref at);
        return (new(at.X, at.Y, 2, info.CaretAt.Bottom - info.CaretAt.Top), MonitorFromPoint(at, 2));
    }
}
