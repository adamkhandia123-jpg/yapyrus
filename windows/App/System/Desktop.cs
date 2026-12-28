using System.Diagnostics;
using Interop.UIAutomationClient;
using Microsoft.Win32;

namespace Yapyrus;

/// Finding and opening apps, moving their windows and pressing their buttons.
static class Desktop
{
    static Dictionary<string, string>? apps;

    /// Every app in the Start menu, by name.
    static Dictionary<string, string> Apps()
    {
        if (apps is not null) return apps;
        var found = new Dictionary<string, string>();
        // Old parts of Windows like this need a thread of a particular kind.
        var thread = new Thread(() =>
        {
            try
            {
                dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("Shell.Application")!)!;
                foreach (dynamic item in shell.NameSpace("shell:AppsFolder").Items()) found.TryAdd((string)item.Name, (string)item.Path);
            }
            catch (Exception) { }
        });
        thread.SetApartmentState(ApartmentState.STA);
        thread.Start();
        thread.Join(8000);
        return apps = found;
    }

    public static void WarmUp() => Task.Run(Apps);

    public static string? NameOf(nint window)
    {
        if (window == 0) return null;
        Win32.GetWindowThreadProcessId(window, out var id);
        try
        {
            using var process = Process.GetProcessById((int)id);
            try { if (process.MainModule?.FileVersionInfo.FileDescription is { Length: > 0 and < 40 } name) return name.Trim(); } catch (Exception) { }
            return process.ProcessName;
        }
        catch (Exception) { return null; }
    }

    static bool IsReal(nint w) => Win32.IsWindowVisible(w) && Win32.GetWindow(w, 4) == 0 && Win32.GetWindowTextLengthW(w) > 0 && (Win32.GetStyle(w, -20) & 0x80) == 0;

    static List<nint> Windows()
    {
        var all = new List<nint>();
        Win32.EnumWindows((w, _) => { if (IsReal(w)) all.Add(w); return true; }, 0);
        return all;
    }

    static nint WindowOf(string app)
    {
        var named = Windows().Select(w => (Window: w, Name: NameOf(w))).Where(p => p.Name is not null).ToList();
        return AppFinder.Best(app, named.Select(p => p.Name!)) is { } best ? named.First(p => p.Name == best).Window : 0;
    }

    /// Brings the app forward, opening it first if need be. Returns its window, or a reason it couldn't.
    public static async Task<(nint Window, string? Problem)> Open(string app)
    {
        if (WindowOf(app) is var open and not 0) { Forward(open); return (open, null); }
        if (AppFinder.Best(app, Apps().Keys) is not { } name) return (0, $"Couldn’t find {app}");
        var before = Windows().ToHashSet();
        try { Process.Start(new ProcessStartInfo("explorer.exe", $"\"shell:AppsFolder\\{Apps()[name]}\"") { UseShellExecute = false }); }
        catch (Exception) { return (0, $"Couldn’t open {app}"); }
        for (var i = 0; i < 40; i++)
        {
            await Task.Delay(150);
            var fresh = Windows().FirstOrDefault(w => !before.Contains(w));
            if (fresh != 0) { await Task.Delay(150); return (fresh, null); }
            if (WindowOf(name) is var found and not 0) return (found, null);
        }
        return (0, null); // opened, but with nothing to move
    }

    public static void Forward(nint window)
    {
        if (Win32.IsIconic(window)) Win32.ShowWindow(window, 9);
        // Windows only lets an app do this just after a key press, so make one that does nothing.
        Keys.Send(0xE8);
        Win32.SetForegroundWindow(window);
    }

    public static bool Move(nint window, Place place)
    {
        if (window == 0) return false;
        if (place == Place.Away) return Win32.ShowWindow(window, 6);
        if (place == Place.Full) return Win32.ShowWindow(window, 3) || Win32.IsZoomed(window);
        if (Win32.IsZoomed(window) || Win32.IsIconic(window)) Win32.ShowWindow(window, 9);
        if (!Win32.GetWindowRect(window, out var outer)) return false;
        // Windows has an invisible border, so the part you see is smaller than the window.
        var seen = Win32.DwmGetWindowAttribute(window, 9, out var visible, 16) == 0 ? visible.Box : outer.Box;
        var here = Win32.MonitorFromWindow(window, 2);
        var area = Win32.Display(here).Work;
        var target = place.Frame(area, seen);
        if (place == Place.NextScreen)
        {
            var all = new List<nint>();
            Win32.EnumDisplayMonitors(0, 0, (nint m, nint _, ref Win32.Rect _, nint _) => { all.Add(m); return true; }, 0);
            if (all.Count < 2) return false;
            var to = Win32.Display(all[(all.IndexOf(here) + 1) % all.Count]).Work;
            // Same spot and share of the screen as before.
            target = new(to.X + (seen.X - area.X) / area.Width * to.Width, to.Y + (seen.Y - area.Y) / area.Height * to.Height,
                Math.Min(to.Width, seen.Width / area.Width * to.Width), Math.Min(to.Height, seen.Height / area.Height * to.Height));
        }
        var edge = outer.Box;
        int x = (int)Math.Round(target.X - (seen.X - edge.X)), y = (int)Math.Round(target.Y - (seen.Y - edge.Y));
        int w = (int)Math.Round(target.Width + edge.Width - seen.Width), h = (int)Math.Round(target.Height + edge.Height - seen.Height);
        return Win32.SetWindowPos(window, 0, x, y, w, h, 0x4 | 0x10 | 0x200);
    }

    static string Plain(string? s) => new((s ?? "").ToLowerInvariant().Where(char.IsLetterOrDigit).ToArray());

    /// Presses the button, link, tab or menu with exactly this name in the front window. It never looks at the screen.
    public static Task<bool> Click(nint window, string name) => Task.Run(() =>
    {
        try
        {
            var ui = new CUIAutomation8Class();
            const int type = 30003, invoke = 10000, select = 10010, toggle = 10015, expand = 10005;
            IUIAutomationCondition? any = null;
            foreach (var kind in new[] { 50000, 50005, 50019, 50011, 50013, 50002, 50031, 50007 }) // button, link, tab, menu item, radio, checkbox, split button, list item
            {
                var one = ui.CreatePropertyCondition(type, kind);
                any = any is null ? one : ui.CreateOrCondition(any, one);
            }
            var cache = ui.CreateCacheRequest();
            cache.AddProperty(30005);
            var found = ui.ElementFromHandle(window).FindAllBuildCache(TreeScope.TreeScope_Descendants, any, cache);
            var wanted = Plain(name);
            for (var i = 0; i < found.Length; i++)
            {
                var item = found.GetElement(i);
                if (Plain(item.CachedName) != wanted) continue;
                if (item.GetCurrentPattern(invoke) is IUIAutomationInvokePattern press) { press.Invoke(); return true; }
                if (item.GetCurrentPattern(select) is IUIAutomationSelectionItemPattern choose) { choose.Select(); return true; }
                if (item.GetCurrentPattern(toggle) is IUIAutomationTogglePattern flip) { flip.Toggle(); return true; }
                if (item.GetCurrentPattern(expand) is IUIAutomationExpandCollapsePattern open) { open.Expand(); return true; }
            }
        }
        catch (Exception) { }
        return false;
    });

    public static async Task Glide(Scroll way)
    {
        if (way is Scroll.Top or Scroll.Bottom) { Keys.Send(0x11, way == Scroll.Top ? 0x24 : 0x23); return; }
        for (var i = 0; i < 12; i++) { Keys.Wheel(way == Scroll.Up ? 60 : -60); await Task.Delay(12); } // in small steps, so it glides
    }

    public static void Browse(string address) => Process.Start(new ProcessStartInfo(address) { UseShellExecute = true });

    const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    public static bool OpensAtLogin
    {
        get { using var key = Registry.CurrentUser.OpenSubKey(RunKey); return key?.GetValue("Yapyrus") is not null; }
        set
        {
            using var key = Registry.CurrentUser.CreateSubKey(RunKey);
            if (value) key.SetValue("Yapyrus", $"\"{Environment.ProcessPath}\" --quiet"); else key.DeleteValue("Yapyrus", false);
        }
    }

    public static (int? Battery, bool Charging) Battery() =>
        Win32.GetSystemPowerStatus(out var p) && p.Percent <= 100 && (p.Flag & 128) == 0 ? (p.Percent, p.Plugged == 1) : (null, false);
}
